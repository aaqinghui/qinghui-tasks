// Portable habit facts use explicit local dates and UTC instants.
// A rule applies from its own day until superseded; old achievements keep
// their original targets. Identity metadata never goes into journal text.
import 'dart:convert';
import 'package:characters/characters.dart';
import '../services/local_date.dart';

typedef HabitJson = Map<String, dynamic>;

enum HabitKind {
  check('完成一次', '次'),
  count('次数', '次'),
  quantity('数量', '杯'),
  minutes('时长', '分钟');

  const HabitKind(this.label, this.unit);
  final String label, unit;
}

enum HabitPeriod {
  morning('上午'),
  afternoon('下午'),
  evening('晚上'),
  any('全天');

  const HabitPeriod(this.label);
  final String label;
}

enum HabitMode { daily, weekdays, weekQuota }

enum HabitState { active, future, paused, ended, archived, deleted }

void requireHabit(bool valid, String message) {
  if (!valid) throw FormatException(message);
}

bool habitDayValid(Object? d) =>
    d is String && d.length == 10 && isValidIsoDate(d);
bool habitAmount(Object? n) => n is int && n >= 1 && n <= 999999;
final _id = RegExp(r'^[a-zA-Z0-9_-]{1,80}$');

/// A serializable row. The stamp points to the operation that produced it.
class HabitFact {
  const HabitFact(
    this.type,
    this.id,
    this.owner,
    this.day,
    this.value, [
    this.stamp = '',
  ]);
  final String type, id, owner, day, stamp;
  final HabitJson value;
  String get key => '$type/$id';
  String get scope => switch (type) {
    'note' => 'journal',
    'setting' => 'preferences',
    _ => 'core',
  };
  bool get voided => value['voidedAt'] != null;
  HabitFact withValues(HabitJson fields) =>
      HabitFact(type, id, owner, day, {...value, ...fields}, stamp);
  HabitFact marked(String version) =>
      HabitFact(type, id, owner, day, value, version);
  HabitJson json({bool local = true}) => {
    'type': type,
    'id': id,
    'owner': owner,
    'day': day,
    'value': value,
    if (local) 'stamp': stamp,
  };
  factory HabitFact.read(HabitJson m) {
    final f = HabitFact(
      m['type'],
      m['id'],
      m['owner'],
      m['day'],
      m['value'],
      m['stamp'] ?? '',
    );
    f.validate();
    return f;
  }
  void validate() {
    final v = value;
    requireHabit(
      _id.hasMatch(owner) && (day.isEmpty || habitDayValid(day)),
      '无效习惯或日期',
    );
    if (type == 'habit' || type == 'setting') {
      requireHabit(day.isEmpty && owner == id, '无效主键');
    } else {
      requireHabit(
        day.isNotEmpty &&
            ((type == 'entry' || type == 'break')
                ? _id.hasMatch(id)
                : id == '$owner@$day'),
        '无效明细',
      );
    }
    void shape(String keys) {
      final fields = keys.split(' ').toSet();
      requireHabit(
        v.keys.toSet().containsAll(fields) && fields.containsAll(v.keys),
        '不支持的习惯字段',
      );
    }

    bool instant(Object? t) => t is int && t >= 0;
    void time(HabitJson item) {
      requireHabit(
        instant(item['recordedAt']) &&
            item['zone'] is String &&
            (item['zone'] as String).length <= 80 &&
            item['offsetMinutes'] is int &&
            (item['offsetMinutes'] as int).abs() <= 840 &&
            item['backfilled'] is bool,
        '无效打卡时间',
      );
    }

    if (v.containsKey('voidedAt')) {
      requireHabit(!voided || instant(v['voidedAt']), '无效的撤回时间');
    }
    switch (type) {
      case 'habit':
        shape(
          'name period kind unit step startDay endDay reminderMinutes journalShortcut iconKey colorKey sortKey archivedOn deletedOn createdAt updatedAt',
        );
        final h = Habit(this);
        requireHabit(
          h.name.trim() == h.name &&
              h.name.isNotEmpty &&
              h.name.characters.length <= 60 &&
              utf8.encode(h.name).length <= 1024,
          '习惯名称应为 1–60 个字符',
        );
        requireHabit(
          h.unit.trim() == h.unit &&
              h.unit.isNotEmpty &&
              h.unit.characters.length <= 12 &&
              utf8.encode(h.unit).length <= 128 &&
              (h.kind == HabitKind.quantity || h.unit == h.kind.unit),
          '请填写 1–12 个字符的单位',
        );
        requireHabit(
          habitAmount(h.step) && (h.kind != HabitKind.check || h.step == 1),
          '快捷增加量无效',
        );
        requireHabit(
          habitDayValid(h.start) &&
              [
                h.end,
                h.archived,
                h.deleted,
              ].every((d) => d == null || habitDayValid(d)) &&
              (h.end == null || h.end!.compareTo(h.start) >= 0),
          '结束日不能早于开始日',
        );
        requireHabit(
          h.reminders.length <= 32 &&
              h.reminders.every((n) => n >= 0 && n < 1440) &&
              h.reminders.toSet().length == h.reminders.length,
          '提醒时间不正确',
        );
        requireHabit(
          v['journalShortcut'] is bool &&
              v['sortKey'] is int &&
              instant(v['createdAt']) &&
              instant(v['updatedAt']) &&
              h.icon >= 0 &&
              h.icon < 10 &&
              h.color >= 0 &&
              h.color < 5 &&
              HabitPeriod.values.any((p) => p.name == v['period']),
          '习惯设置无效',
        );
      case 'rule':
        shape('target mode weekdayMask quotaDays voidedAt');
        final plan = HabitRule.from(this);
        requireHabit(habitAmount(plan.target), '目标应为 1–999999 的整数');
        requireHabit(
          plan.weekly ? plan.quota >= 1 && plan.quota <= 7 : plan.quota == 0,
          '请选择每周天数',
        );
        requireHabit(
          plan.mode == HabitMode.weekdays
              ? plan.mask >= 1 && plan.mask <= 127
              : plan.mask == 0,
          '请至少选择一天',
        );
      case 'break':
        shape('reason untilDay voidedAt');
        final until = v['untilDay'];
        requireHabit(
          ['pause', 'archive', 'delete', 'ended'].contains(v['reason']) &&
              (voided
                  ? until == day
                  : until == null ||
                        habitDayValid(until) && day.compareTo(until) < 0),
          '无效的暂停区间',
        );
      case 'entry':
        shape('amount recordedAt zone offsetMinutes backfilled voidedAt');
        requireHabit(habitAmount(v['amount']), '请填写 1–999999 的整数');
        time(v);
      case 'day':
        shape('checks removedCheckIds skipState');
        requireHabit(['open', 'skipped'].contains(v['skipState']), '无效打卡状态');
        for (final e in (v['checks'] as HabitJson).entries) {
          requireHabit(
            _id.hasMatch(e.key) &&
                e.value is HabitJson &&
                (e.value as HabitJson).length == 4,
            '无效勾选',
          );
          time(e.value);
        }
        for (final id in v['removedCheckIds'] as List) {
          requireHabit(id is String && _id.hasMatch(id), '无效撤销');
        }
      case 'note':
        shape('text updatedAt cleared');
        final text = v['text'] as String;
        requireHabit(
          utf8.encode(text).length <= 8192 &&
              v['cleared'] == text.isEmpty &&
              instant(v['updatedAt']),
          '日志内容无效或超过 8 KiB',
        );
      case 'setting':
        shape('value');
        requireHabit(
          (['todayVisible', 'calendarVisible', 'todayCollapsed'].contains(id) &&
                  v['value'] is bool) ||
              (id == 'tabPosition' &&
                  v['value'] is int &&
                  v['value'] >= -1 &&
                  v['value'] <= 5),
          '无效偏好',
        );
      default:
        throw const FormatException('不支持的习惯类型');
    }
  }
}

/// Configuration shared by the editor, templates and command handler.
class HabitDraft {
  const HabitDraft({
    required this.name,
    this.kind = HabitKind.check,
    this.period = HabitPeriod.any,
    this.unit = '杯',
    this.step = 1,
    this.target = 1,
    this.mask = 0,
    this.quota = 0,
    this.icon = 0,
    this.color = 0,
    this.start,
    this.end,
    this.reminders = const [],
    this.journal = false,
  });
  final String name, unit;
  final int step, target, mask, quota, icon, color;
  final HabitKind kind;
  final HabitPeriod period;
  final String? start, end;
  final List<int> reminders;
  final bool journal;
  HabitJson fields(String startDay) => {
    'name': name.trim(),
    'kind': kind.name,
    'period': period.name,
    'unit': kind == HabitKind.quantity ? unit.trim() : kind.unit,
    'step': step,
    'startDay': start ?? startDay,
    'endDay': end,
    'reminderMinutes': reminders.toSet().toList()..sort(),
    'journalShortcut': journal,
    'iconKey': icon,
    'colorKey': color,
  };
  HabitJson get rule => {
    'target': target,
    'weekdayMask': mask,
    'quotaDays': quota,
    'mode':
        (quota > 0
                ? HabitMode.weekQuota
                : mask > 0
                ? HabitMode.weekdays
                : HabitMode.daily)
            .name,
    'voidedAt': null,
  };
}

/// Header values do not carry a mutable daily total.
class Habit {
  const Habit(this.fact);
  final HabitFact fact;
  String get id => fact.id;
  HabitJson get data => fact.value;
  String get name => data['name'];
  String get unit => data['unit'];
  int get step => data['step'];
  int get sortKey => data['sortKey'];
  int get icon => data['iconKey'];
  int get color => data['colorKey'];
  String get start => data['startDay'];
  String? get end => data['endDay'];
  String? get archived => data['archivedOn'];
  String? get deleted => data['deletedOn'];
  HabitKind get kind => HabitKind.values.byName(data['kind']);
  HabitPeriod get period => HabitPeriod.values.byName(data['period']);
  List<int> get reminders => (data['reminderMinutes'] as List).cast<int>();
  bool get journal => data['journalShortcut'];
}

/// A historical target, effective from a local date (inclusive).
class HabitRule {
  HabitRule.from(this.fact)
    : mode = HabitMode.values.byName(fact.value['mode']),
      target = fact.value['target'],
      mask = fact.value['weekdayMask'],
      quota = fact.value['quotaDays'];
  final HabitFact fact;
  final HabitMode mode;
  final int target, mask, quota;
  bool get weekly => mode == HabitMode.weekQuota;
  bool planned(DateTime date) =>
      mode != HabitMode.weekdays || mask & (1 << (date.weekday - 1)) != 0;
  String get frequency => weekly
      ? '每周任选 $quota 天'
      : mask == 0
      ? '每天'
      : '每周${[for (var i = 0; i < 7; i++)
          if (mask & (1 << i) != 0) '一二三四五六日'[i]].join('、')}';
}

/// Stable observed-remove semantics: do not let unseen completions disappear.
Set<String> activeChecks(HabitJson? v) => v == null
    ? <String>{}
    : ((v['checks'] as HabitJson).keys.toSet()
        ..removeAll((v['removedCheckIds'] as List).cast<String>()));
HabitJson emptyHabitDay() => {
  'checks': <String, dynamic>{},
  'removedCheckIds': <String>[],
  'skipState': 'open',
};
