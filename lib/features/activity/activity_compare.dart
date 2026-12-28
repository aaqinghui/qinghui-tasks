// Compare grapheme clusters within bounded windows. Never reconstruct a saved
// version from markup or a diff. Both copy and restore fetch the source again.
// A foreground resume or an expiry timer invalidates a stale preview.
part of 'activity_page.dart';

String _value(Object? v) {
  if (v == null || v == '') return '未设置';
  if (v is Map && v.containsKey('kind')) {
    final n = v['interval'] ?? 1;
    final unit = const {
      'daily': '天',
      'weekly': '周',
      'monthly': '月',
      'yearly': '年',
    }[v['kind']];
    final label = unit == null ? _value(v['kind']) : '每${n == 1 ? '' : n}$unit';
    return v['until'] == null ? label : '$label · 至 ${v['until']}';
  }
  if (v is bool) return v ? '是' : '否';
  if (v is List && v.length == 4 && (v.first == null || v.first is String)) {
    String when(Object? d, Object? m) =>
        [?d, if (m is int) formatWallTime(m), if (m is String) m].join(' ');
    final parts = [
      when(v[0], v[1]),
      when(v[2], v[3]),
    ].where((s) => s.isNotEmpty);
    return parts.isEmpty ? '未设置' : parts.join(' 至 ');
  }
  if (v is List) {
    return v
        .map(
          (r) => r is List && r.last is int
              ? formatWallTime(r.last as int)
              : r.toString(),
        )
        .join('、');
  }
  return const {
        'open': '待办',
        'completed': '已完成',
        'cancelled': '已放弃',
        'low': '低',
        'medium': '中',
        'high': '高',
        'none': '无',
        'daily': '每天',
        'weekly': '每周',
        'monthly': '每月',
      }[v] ??
      v.toString();
}

class _ActivityDetail extends ConsumerStatefulWidget {
  const _ActivityDetail({required this.id, required this.hasDraft});
  final String id;
  final bool hasDraft;
  @override
  ConsumerState<_ActivityDetail> createState() => _ActivityDetailState();
}

class _ActivityDetailState extends ConsumerState<_ActivityDetail>
    with WidgetsBindingObserver {
  Timer? _check;
  StreamSubscription<void>? _changes;
  ModalRoute<dynamic>? _confirmRoute;
  int? _nextExpiry;
  void _revalidate() {
    if (!mounted) return;
    final repo = ref.read(taskRepositoryProvider);
    final value = _read();
    _check?.cancel();
    final expires = repo.historyExpiresAt(widget.id);
    if (value == null ||
        value.expired ||
        value.before == null && value.after == null) {
      final route = _confirmRoute;
      _confirmRoute = null;
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
    } else if (expires != null && expires > repo.historyNow) {
      _check = Timer(
        Duration(milliseconds: expires - repo.historyNow),
        _revalidate,
      );
    }
    if (expires != _nextExpiry || value == null || value.expired) {
      _nextExpiry = expires;
      setState(() {});
    }
  }

  final _expanded = <bool>{};
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _changes = ref.read(taskRepositoryProvider).historyChanges.listen((_) {
      if (mounted) scheduleMicrotask(_revalidate);
    });
    _revalidate();
  }

  @override
  void dispose() {
    _check?.cancel();
    _changes?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) _revalidate();
  }

  TaskActivity? _read() => ref
      .read(taskRepositoryProvider)
      .activities(eventId: widget.id, includeText: true)
      .firstOrNull;
  Future<void> _copy(bool after) async {
    final latest = _read();
    final value = after ? latest?.after : latest?.before;
    final messenger = ScaffoldMessenger.of(context);
    if (value == null) {
      showQhMessage(messenger, '原文已不可用');
      setState(() {});
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) showQhMessage(messenger, '原文已复制');
    } on PlatformException {
      if (mounted) showQhMessage(messenger, '复制失败，请重试');
    }
  }

  Future<void> _restore(bool after) async {
    final repo = ref.read(taskRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final preview = repo.previewHistory(widget.id, useAfter: after);
      if (preview.target == preview.current) {
        showQhMessage(messenger, '已与当前一致');
        return;
      }
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          _confirmRoute = ModalRoute.of(ctx);
          return AlertDialog(
            scrollable: true,
            title: Text('恢复${_field(preview.event)}？'),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('当前内容'),
                Text(preview.current.isEmpty ? '（空）' : preview.current),
                const Divider(),
                const Text('将恢复为'),
                Text(preview.target.isEmpty ? '（空）' : preview.target),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('确认恢复'),
              ),
            ],
          );
        },
      );
      _confirmRoute = null;
      if (!mounted ||
          confirm != true ||
          !identical(repo, ref.read(taskRepositoryProvider))) {
        return;
      }
      final task = repo.restoreHistory(preview);
      final op = repo.lastTextOperation(task.id);
      ref.read(taskControllerProvider.notifier).refresh();
      showTextUndo(context, ref, op, restored: true);
      Navigator.pop(context);
    } on TaskValidationException catch (e) {
      if (mounted) {
        showQhMessage(messenger, e.message);
        setState(() {});
      }
    } on Exception {
      if (mounted) showQhMessage(messenger, '恢复失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(taskControllerProvider);
    ref.listen(
      taskControllerProvider,
      (_, next) => scheduleMicrotask(_revalidate),
    );
    final event = _read();
    if (event == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('记录已不可用')),
      );
    }
    final values = event.data;
    final allowed =
        event.textEdit &&
        event.data['superseded'] != true &&
        !widget.hasDraft &&
        ref
                .read(taskRepositoryProvider)
                .findById(event.taskId!, includeDeleted: false) !=
            null;
    final before = event.before, after = event.after;
    final instant = event.occurred;
    final style = Theme.of(context).textTheme;
    final zone = values['offsetMinutes'];
    final offset = zone is int
        ? 'UTC${zone < 0 ? '-' : '+'}${(zone.abs() ~/ 60).toString().padLeft(2, '0')}:${(zone.abs() % 60).toString().padLeft(2, '0')}'
        : '';
    final original = zone is int
        ? instant.toUtc().add(Duration(minutes: zone))
        : instant;
    String stamp(DateTime d) =>
        d.toIso8601String().substring(0, 19).replaceFirst('T', ' ');
    return Scaffold(
      appBar: AppBar(
        title: Text(event.textEdit ? '${_field(event)}变更' : '动态详情'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(QhSpacing.md),
          children: [
            Text(_action(event), style: style.titleLarge),
            if (event.stepMarker != null) Text('待办 · ${event.stepMarker}'),
            if (values['coverage'] == 'server') const Text('服务端记录时间'),
            Text(
              '${stamp(original)} $offset · ${_sources[event.source] ?? '来源未知'}',
            ),
            if (instant != event.committed)
              Text('保存于 ${stamp(event.committed)}（本机时间）'),
            if (event.originalDate != null) Text('原定 ${event.originalDate}'),
            const SizedBox(height: QhSpacing.md),
            if (event.expired)
              const Text('历史文字已过期或已清理')
            else if (values['text'] == true && before == null && after == null)
              const Text('此设备没有历史原文')
            else ...[
              if (before != null) _version('修改前', before, after, false),
              if (after != null) _version('修改后', after, before, true),
              if (widget.hasDraft && event.textEdit)
                const Text('请先返回详情处理未保存的修改'),
              if (allowed && before != null)
                FilledButton(
                  onPressed: () => _restore(false),
                  child: Text('恢复修改前的${_field(event)}'),
                ),
              if (allowed && after != null)
                TextButton(
                  onPressed: () => _restore(true),
                  child: Text('恢复修改后的${_field(event)}'),
                ),
            ],
            if (event.kind != 'resolve' &&
                (values.containsKey('from') || values.containsKey('to')))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(QhSpacing.md),
                  child: Text(
                    '${_value(values['from'])} → ${_value(values['to'])}',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _version(String label, String value, String? other, bool after) {
    final palette = QhPalette.of(context);
    final fold = value.length > 480 || '\n'.allMatches(value).length > 8;
    final folded = fold && !_expanded.contains(after);
    final shown = folded ? _excerpt(value, other) : value;
    final compared = other != null && folded ? _excerpt(other, value) : other;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(QhSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(label, style: Theme.of(context).textTheme.titleMedium),
                if (fold)
                  TextButton(
                    onPressed: () => setState(() {
                      if (folded) {
                        _expanded.add(after);
                      } else {
                        _expanded.remove(after);
                      }
                    }),
                    child: Text(folded ? '展开全文' : '收起全文'),
                  ),
                TextButton(
                  onPressed: () => _copy(after),
                  child: const Text('复制原文'),
                ),
              ],
            ),
            if (value.isEmpty)
              const Text('（空）')
            else if (compared == null || shown.length + compared.length > 65536)
              Text(shown)
            else
              Text.rich(
                TextSpan(
                  children: _highlight(
                    shown,
                    compared,
                    TextStyle(
                      backgroundColor: after
                          ? palette.greenSoft
                          : palette.redSoft,
                      decoration: after
                          ? TextDecoration.underline
                          : TextDecoration.lineThrough,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// Anchor the preview at the first changed grapheme, not the first line of
// the document. Ellipses never enter the clipboard or a restore command.
String _excerpt(String value, String? other) {
  final source = value.characters;
  final reference = other?.characters.iterator;
  var equal = 0;
  if (reference != null) {
    for (final glyph in source) {
      if (!reference.moveNext() || reference.current != glyph) break;
      equal++;
    }
  }
  final start = equal > 45 ? equal - 45 : 0;
  final excerpt = source.skip(start).take(160).toString();
  return '${start > 0 ? '…' : ''}$excerpt${start + 160 < source.length ? '…' : ''}';
}

// Re-synchronize small edits at the next shared span. Bound the scan for
// wholesale replacements and display the raw unmatched range in that case.
List<TextSpan> _highlight(String text, String other, TextStyle changed) {
  final a = text.characters.toList(), b = other.characters.toList();
  var i = 0, j = 0, end = a.length, last = b.length;
  while (end > 0 && last > 0 && a[end - 1] == b[last - 1]) {
    end--;
    last--;
  }
  final spans = <TextSpan>[];
  void emit(int left, int right, bool mark) {
    if (right > left) {
      spans.add(
        TextSpan(
          text: a.sublist(left, right).join(),
          style: mark ? changed : null,
        ),
      );
    }
  }

  while (i < end) {
    final start = i;
    while (i < end && j < last && a[i] == b[j]) {
      i++;
      j++;
    }
    emit(start, i, false);
    if (i == end) break;
    var x = end, y = last;
    if (spans.length < 128) {
      search:
      for (var d = 1; d <= 48; d++) {
        for (var k = 0; k <= d; k++) {
          final l = i + k, r = j + d - k;
          if (l < end &&
              r < last &&
              a[l] == b[r] &&
              (l + 1 == end || r + 1 == last || a[l + 1] == b[r + 1])) {
            x = l;
            y = r;
            break search;
          }
        }
      }
    }
    emit(i, x, true);
    i = x;
    j = y;
  }
  emit(end, a.length, false);
  return spans;
}
