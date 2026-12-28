// All user actions are local commands, including recovery and backfill.
// A removal acts on the observations captured before the user confirms.
// Transactions include the original request identity and the resulting rows.
part of 'habit_repository.dart';

extension HabitCommands on HabitRepository {
  HabitFact _rule(String id, String d, HabitJson v) =>
      HabitFact('rule', '$id@$d', id, d, v);
  int _nextSort() =>
      ((db
                  .select(
                    "SELECT max(json_extract(value,'\$.sortKey')) AS n FROM habits",
                  )
                  .single['n']
              as int?) ??
          0) +
      1024;

  String create(HabitDraft draft, {String? commandId}) => _write(
    commandId,
    ['create', draft.fields(draft.start ?? ''), draft.rule],
    (out) {
      final id = _uuid();
      final start = draft.start ?? today;
      out.add(
        HabitFact('habit', id, id, '', {
          ...draft.fields(start),
          'createdAt': now,
          'updatedAt': now,
          'sortKey': _nextSort(),
          'archivedOn': null,
          'deletedOn': null,
        }),
      );
      out.add(_rule(id, start, draft.rule));
      return id;
    },
  );
  void edit(
    String id,
    HabitDraft draft, {
    String? stamp,
    String? planStamp,
    bool cancelPending = false,
  }) {
    _write(null, ['edit', id], (out) {
      final p = one(id, date: clock());
      final h = p.habit;
      final old = p.rule(today);
      requireHabit(
        h.deleted == null &&
            (stamp == null || stamp == h.fact.stamp) &&
            (planStamp == null || planStamp == p.rules.first.fact.stamp),
        '习惯已更新，请重新打开',
      );
      final fields = draft.fields(h.start);
      requireHabit(
        h.start == fields['startDay'] &&
            h.unit == fields['unit'] &&
            h.kind == draft.kind,
        '如需更换计量方式，请复制为新习惯',
      );
      requireHabit(
        draft.end == null ||
            draft.end == h.end ||
            draft.end!.compareTo(today) >= 0,
        '不能截断已有历史',
      );
      if (h.end != null && h.end!.compareTo(today) < 0) {
        requireHabit(h.end == draft.end, '请从管理页续期');
      }
      out.add(
        h.fact.withValues({
          ...fields,
          if (h.period != draft.period) 'sortKey': _nextSort(),
          'updatedAt': now,
        }),
      );
      final next = p.pending;
      if (h.start.compareTo(today) > 0) {
        out.add(_rule(id, h.start, draft.rule));
      } else {
        final same = const DeepCollectionEquality().equals(
          draft.rule,
          old.fact.value,
        );
        final effective = isoDate(
          old.weekly || draft.quota > 0
              ? addCalendarDays(habitMonday(clock()), 7)
              : addCalendarDays(clock(), 1),
        );
        if (next != null &&
            (same || cancelPending || next.fact.day != effective)) {
          out.add(next.fact.withValues({'voidedAt': now}));
        }
        if (!same && !cancelPending) {
          requireHabit(
            draft.end == null || draft.end!.compareTo(effective) >= 0,
            '新目标生效日期超出结束日期',
          );
          out.add(_rule(id, effective, draft.rule));
        }
      }
      return id;
    });
  }

  /// Move within the displayed section; one group contains every changed key.
  void reorder(List<String> ids) {
    if (ids.length < 2) return;
    _write(null, ['order', ids], (out) {
      final items = [for (final id in ids) find('habit', id)!];
      final keys = items.map((f) => Habit(f).sortKey).toList()..sort();
      final unique = keys.toSet().length == keys.length;
      for (int i = 0; i < ids.length; i++) {
        out.add(
          items[i].withValues({
            'sortKey': unique ? keys[i] : (i + 1) * 1024,
            'updatedAt': now,
          }),
        );
      }
      return ids.first;
    });
  }

  void lifecycle(String id, String action, {String? until, String? stamp}) {
    _write(null, [action, id, until], (out) {
      final at = today;
      final p = one(id, date: clock());
      final h = p.habit;
      requireHabit(
        (h.deleted == null || action == 'restore') &&
            (stamp == null || h.fact.stamp == stamp),
        '状态已变化，请重新查看',
      );
      void open(String reason, String from, String? to) {
        out.add(
          HabitFact('break', _uuid(), id, from, {
            'reason': reason,
            'untilDay': to,
            'voidedAt': null,
          }),
        );
      }

      void close(String reason) {
        final active = p.breaks.where(
          (b) =>
              b.value['reason'] == reason &&
              b.day.compareTo(at) <= 0 &&
              (b.value['untilDay'] == null ||
                  at.compareTo(b.value['untilDay']) < 0),
        );
        requireHabit(active.isNotEmpty, '该状态已结束');
        for (final b in active) {
          out.add(
            b.withValues({
              'untilDay': at,
              'voidedAt': b.day == at ? now : null,
            }),
          );
        }
      }

      final changes = <String, dynamic>{'updatedAt': now};
      switch (action) {
        case 'pause':
          requireHabit(p.state == HabitState.active, '当前不能暂停');
          open('pause', at, until);
        case 'resume':
          close('pause');
        case 'archive':
          requireHabit(h.archived == null, '已归档');
          open('archive', at, null);
          changes['archivedOn'] = at;
        case 'unarchive':
          close('archive');
          changes['archivedOn'] = null;
        case 'delete':
          open('delete', at, null);
          changes['deletedOn'] = at;
        case 'restore':
          close('delete');
          changes['deletedOn'] = null;
        case 'renew':
          requireHabit(
            p.state == HabitState.ended &&
                (until == null || until.compareTo(at) >= 0),
            '续期日期无效',
          );
          final first = isoDate(addCalendarDays(parseIsoDate(h.end)!, 1));
          if (first.compareTo(at) < 0) open('ended', first, at);
          changes['endDay'] = until;
          out.add(_rule(id, at, p.rule(at).fact.value));
        default:
          throw const FormatException('无效的管理操作');
      }
      out.add(h.fact.withValues(changes));
      return id;
    });
  }

  HabitProjector _editable(String id, String day) {
    final d = parseIsoDate(day);
    requireHabit(d != null && day.compareTo(today) <= 0, '不能提前打卡');
    final p = one(id, date: d);
    final result = p.day(d!);
    requireHabit(
      p.habit.deleted == null &&
          p.habit.archived == null &&
          result.planned &&
          !result.rest &&
          !result.conflict,
      '该日期目前不可修改',
    );
    return p;
  }

  HabitFact _state(HabitProjector p, String d) =>
      p.days[d] ??
      HabitFact('day', '${p.habit.id}@$d', p.habit.id, d, emptyHabitDay());
  HabitJson _time(String d) {
    final n = clock();
    return {
      'recordedAt': n.millisecondsSinceEpoch,
      'zone': systemTimezoneId(),
      'offsetMinutes': n.timeZoneOffset.inMinutes,
      'backfilled': d != isoDate(n),
    };
  }

  /// The returned ID addresses the exact check or increment for undo.
  String record(String id, String day, {int? amount, String? commandId}) =>
      _write(commandId, ['record', id, day, amount], (out) {
        final p = _editable(id, day);
        final state = _state(p, day);
        requireHabit(state.value['skipState'] != 'skipped', '请先取消跳过');
        final key = _uuid();
        if (p.habit.kind == HabitKind.check) {
          requireHabit(activeChecks(state.value).isEmpty, '当天已打卡');
          out.add(
            state.withValues({
              'checks': {
                ...state.value['checks'] as HabitJson,
                key: _time(day),
              },
            }),
          );
        } else {
          out.add(
            HabitFact('entry', key, id, day, {
              'amount': amount ?? p.habit.step,
              ..._time(day),
              'voidedAt': null,
            }),
          );
        }
        return key;
      });
  void removeObserved(
    String id,
    String day,
    Set<String> ids, {
    String? commandId,
  }) {
    final seen = ids.toList()..sort();
    _write(commandId, ['removeObserved', id, day, seen], (out) {
      final p = _editable(id, day);
      final state = _state(p, day);
      requireHabit(
        seen.isNotEmpty &&
            seen.every(
              (k) => (state.value['checks'] as HabitJson).containsKey(k),
            ),
        '打卡记录已变化',
      );
      final removed =
          (state.value['removedCheckIds'] as List).cast<String>().toSet()
            ..addAll(seen);
      out.add(state.withValues({'removedCheckIds': removed.toList()..sort()}));
      return id;
    });
  }

  void changeEntry(HabitFact entry, int? amount) {
    _write(null, ['entry', entry.id, amount], (out) {
      final old = find('entry', entry.id);
      requireHabit(
        old != null && !old.voided && old.stamp == entry.stamp,
        '这笔记录已变化，请重新查看',
      );
      _editable(old!.owner, old.day);
      out.add(
        old.withValues(amount == null ? {'voidedAt': now} : {'amount': amount}),
      );
      return entry.id;
    });
  }

  void setSkipped(String id, String day, bool skipped) {
    _write(null, ['skipped', id, day, skipped], (out) {
      final p = _editable(id, day);
      requireHabit(
        !skipped || p.day(parseIsoDate(day)!).amount == 0,
        '请先撤销当天的打卡',
      );
      out.add(
        _state(p, day).withValues({'skipState': skipped ? 'skipped' : 'open'}),
      );
      return id;
    });
  }

  void note(String id, String day, String text, {String? stamp}) {
    _write(null, ['note', id, day], (out) {
      final p = _editable(id, day);
      requireHabit(
        stamp == null || stamp == (p.notes[day]?.stamp ?? ''),
        '日志已更新，请重新核对',
      );
      final value = text.trim().isEmpty ? '' : text;
      out.add(
        HabitFact('note', '$id@$day', id, day, {
          'text': value,
          'cleared': value.isEmpty,
          'updatedAt': now,
        }),
      );
      return id;
    });
  }
}
