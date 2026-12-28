// The editor never writes task data. Confirmation commits a single card;
// previews only consume projected rows and have no real desktop actions.
// A claimed card is distinct from the add request even after process death.
import 'dart:convert';
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../application/desktop_controller.dart';
import '../../application/organizer_controller.dart';
import '../../application/task_controller.dart';
import '../../data/desktop_store.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/desktop_widget.dart';
import '../../domain/models/organizer.dart';
import 'desktop_settings.dart';
import 'desktop_preview.dart';

class DesktopEditor extends ConsumerStatefulWidget {
  const DesktopEditor({
    super.key,
    required this.initial,
    this.card,
    this.claim = false,
  });
  final DesktopConfig initial;
  final DeskCard? card;
  final bool claim;
  @override
  ConsumerState<DesktopEditor> createState() => _DesktopEditorState();
}

class _DesktopEditorState extends ConsumerState<DesktopEditor> {
  late DesktopConfig draft = widget.initial;
  late final String openedScope;
  bool night = false, busy = false, closing = false, showExample = false;
  String error = '';
  final previewKey = GlobalKey();
  bool get dirty =>
      jsonEncode(draft.toJson()) != jsonEncode(widget.initial.toJson());
  @override
  void initState() {
    super.initState();
    openedScope = ref.read(desktopControllerProvider.notifier).scope;
    night =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
        Brightness.dark;
  }

  void change(Map<String, dynamic> values) => setState(() {
    draft = draft.withValues(values);
    error = '';
  });
  Future<void> back() async {
    if (busy || closing) return;
    if (dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('放弃这次修改？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('继续编辑'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('放弃修改'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    close();
  }

  void close() {
    setState(() => closing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> save(String size) async {
    if (busy) return;
    final ctrl = ref.read(desktopControllerProvider.notifier);
    final data = ref.read(desktopProjectionProvider);
    final config = draft.withValues({
      'size': widget.card == null ? size : draft.suggestedSize,
    });
    if (ctrl.scope != openedScope) {
      setState(() => error = '工作区已变化，请返回后重试');
      return;
    }
    if (data.view(config, DateTime.now()).invalid) {
      setState(() => error = '请先选择有效的内容来源');
      return;
    }
    if (config.showAdd && data.input(config) == null) {
      setState(() => error = '请先选择默认存入的清单');
      return;
    }
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final card = widget.card;
      if (card == null) {
        final pin = await ctrl.add(config);
        if (!mounted) return;
        if (!pin) {
          await desktopHelp(
            context,
            ref.read(desktopControllerProvider).harmony,
          );
        }
      } else {
        await ctrl.save(card, config, claim: widget.claim);
      }
      if (mounted) close();
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is StateError ? e.message : '保存失败，请重试或从桌面移除';
        });
      }
    }
  }

  Future<void> choose({bool input = false}) async {
    final store = ref.read(taskControllerProvider);
    final org = ref.read(organizerControllerProvider);
    final entries =
        <
          ({String label, String group, String mode, String id, String project})
        >[];
    final list = draft.kind == DeskKind.list && !input;
    if (list || draft.kind == DeskKind.nextTask) {
      entries.add((
        label: '全部任务',
        group: '所有可用清单',
        mode: 'all',
        id: '',
        project: '',
      ));
    }
    for (final p in store.projects) {
      final folder = org.folders.where((f) => f.id == p.folderId).firstOrNull;
      entries.add((
        label: p.name,
        group: folder?.name ?? '清单',
        mode: 'project',
        id: '',
        project: p.id,
      ));
    }
    if (list) {
      for (final t in org.tags.where(
        (t) => !t.deleted && store.projects.any((p) => p.id == t.projectId),
      )) {
        entries.add((
          label: t.name,
          group: '标签 · ${store.project(t.projectId).name}',
          mode: 'tag',
          id: t.id,
          project: t.projectId,
        ));
      }
      for (final f in org.filters.where((f) => !f.deleted)) {
        entries.add((
          label: f.name,
          group: '已保存筛选器',
          mode: 'filter',
          id: f.id,
          project: '',
        ));
      }
    }
    var query = '';
    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (inner, update) {
          final filtered = entries.indexed
              .where(
                (e) =>
                    '${e.$2.label} ${e.$2.group}'.toLowerCase().contains(query),
              )
              .toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(inner).bottom,
            ),
            child: FractionallySizedBox(
              heightFactor: .8,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(QhSpacing.sm),
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: '搜索清单、标签或筛选器',
                        prefixIcon: Icon(Symbols.search_rounded),
                      ),
                      onChanged: (v) =>
                          update(() => query = v.trim().toLowerCase()),
                    ),
                  ),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(child: Text('没有匹配的内容'))
                        : ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (_, n) {
                              final entry = filtered[n];
                              return ListTile(
                                title: Text(entry.$2.label),
                                subtitle: Text(entry.$2.group),
                                onTap: () => Navigator.pop(ctx, entry.$1),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    final choice = entries[result];
    change(
      input
          ? {'inputProjectId': choice.project}
          : {
              'source': choice.mode,
              'sourceId': choice.id,
              'projectId': choice.project,
              'inputProjectId': null,
              'legacy': false,
            },
    );
  }

  Widget toggle(String label, String key, [bool initial = false]) =>
      SwitchListTile(
        title: Text(label),
        value: draft.flag(key, initial),
        onChanged: (v) => change({key: v}),
      );
  Widget options(
    String label,
    String key,
    Map<String, String> values,
    String fallback,
  ) => Padding(
    padding: const EdgeInsets.all(QhSpacing.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        Wrap(
          spacing: QhSpacing.xs,
          children: [
            for (final e in values.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: draft.text(key, fallback) == e.key,
                onSelected: (_) => change({key: e.key}),
              ),
          ],
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(desktopControllerProvider);
    final ctrl = ref.read(desktopControllerProvider.notifier);
    final data = ref.watch(desktopProjectionProvider);
    final card = widget.card;
    final kind = draft.kind;
    final sizes = kind.sizes(state.harmony);
    final live = card == null ? null : state.find(card.id);
    final size =
        live?.host.size ??
        (sizes.contains(draft.suggestedSize)
            ? draft.suggestedSize
            : sizes.first);
    final changed =
        openedScope != ctrl.scope ||
        card != null && (live == null || live.revision != card.revision);
    final missing = kind == DeskKind.list && draft.source.isEmpty;
    final now = DateTime.now();
    final example = (missing && card == null) || showExample;
    final preview = example ? deskExample(kind) : data.window(draft, now);
    if (example) {
      for (final row in preview['rows'] as List) {
        row['detail'] = [
          if (draft.flag('time', true)) row['detail'],
          if (draft.flag('priority')) '高',
          if (draft.flag('project')) '工作',
        ].join(' · ');
      }
    }
    final f = data.criteria(draft);
    final multi =
        kind == DeskKind.list &&
        f != null &&
        f.projectId == TaskFilterCriteria.all &&
        f.tagId == TaskFilterCriteria.all;
    final hdr = Theme.of(context).textTheme.titleMedium;
    return PopScope(
      canPop: closing || !busy && !dirty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(kind.label),
          actions: [
            IconButton(
              tooltip: '查看效果',
              icon: const Icon(Symbols.visibility_rounded),
              onPressed: () {
                final ctx = previewKey.currentContext;
                if (ctx != null) Scrollable.ensureVisible(ctx);
              },
            ),
            if (card != null)
              IconButton(
                tooltip: '在桌面辨认',
                icon: const Icon(Symbols.pin_drop_rounded),
                onPressed: () async {
                  try {
                    await ctrl.identify(card);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('回桌面查找 ${card.label}，约 30 秒后恢复'),
                        ),
                      );
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(const SnackBar(content: Text('辨认失败，请重试')));
                    }
                  }
                },
              ),
          ],
        ),
        body: SafeArea(
          child: changed
              ? const Center(child: Text('小组件已变化，请返回后重新打开'))
              : AbsorbPointer(
                  absorbing: busy,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(QhSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          key: previewKey,
                          children: [
                            Expanded(
                              child: Text(
                                [
                                  example ? '示例' : '效果预览',
                                  if (card != null) '编号 ${card.label}',
                                  size.isEmpty ? '等待桌面确认尺寸' : size,
                                ].join(' · '),
                                style: hdr,
                              ),
                            ),
                            TextButton(
                              onPressed: () => setState(() => night = !night),
                              child: Text(night ? '浅色壁纸' : '深色壁纸'),
                            ),
                          ],
                        ),
                        DesktopPreview(
                          config: draft,
                          window: preview,
                          host: live?.host,
                          size: size,
                          night: night,
                        ),
                        if (!missing && !kind.staticContent && !draft.private)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () =>
                                  setState(() => showExample = !showExample),
                              child: Text(showExample ? '查看实际内容' : '使用示例预览'),
                            ),
                          ),
                        if (widget.claim &&
                            size.isNotEmpty &&
                            draft.suggestedSize.isNotEmpty &&
                            size != draft.suggestedSize)
                          Text('桌面已按 $size 显示'),
                        if (card == null && sizes.length > 1)
                          options('建议尺寸', 'size', {
                            for (final s in sizes) s: s,
                          }, sizes.first),
                        if (kind == DeskKind.list ||
                            kind == DeskKind.quickAdd ||
                            kind == DeskKind.nextTask ||
                            kind.isList ||
                            kind.large)
                          Card(
                            child: Column(
                              children: [
                                if (kind == DeskKind.list ||
                                    kind == DeskKind.quickAdd ||
                                    kind == DeskKind.nextTask)
                                  ListTile(
                                    title: Text(
                                      kind == DeskKind.quickAdd
                                          ? '默认存入'
                                          : '显示来源',
                                    ),
                                    subtitle: Text(
                                      draft.flag('legacy')
                                          ? '沿用当前页面'
                                          : data.sourceName(draft) ?? '请选择',
                                    ),
                                    trailing: const Icon(
                                      Symbols.chevron_right_rounded,
                                    ),
                                    onTap: () => choose(),
                                  ),
                                if (kind.isList) toggle('仅数量', 'private'),
                                if (kind == DeskKind.today)
                                  toggle('包含逾期', 'overdue', true),
                                if (!draft.private) ...[
                                  if (kind == DeskKind.today)
                                    toggle('无待办时显示未来 7 天', 'future'),
                                  if (kind.isList &&
                                      (f?.includeCompleted ?? true))
                                    toggle('显示已完成', 'completed'),
                                  if (kind.isList)
                                    options('排序', 'sort', {
                                      'auto': '跟随应用',
                                      'date': '时间',
                                      'priority': '优先级',
                                    }, 'auto'),
                                  if (kind.isList)
                                    toggle('显示快速添加', 'add', true),
                                  if (multi && draft.showAdd)
                                    ListTile(
                                      title: const Text('默认存入'),
                                      subtitle: Text(
                                        data.projects[data.input(draft)] ??
                                            '请选择',
                                      ),
                                      onTap: () => choose(input: true),
                                      trailing: const Icon(
                                        Symbols.chevron_right_rounded,
                                      ),
                                    ),
                                  if (kind == DeskKind.quickAdd)
                                    toggle('显示清单名称', 'target', true),
                                  if (kind.large) toggle('显示时间', 'time', true),
                                ],
                              ],
                            ),
                          ),
                        const SizedBox(height: QhSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: Text('样式 · ${draft.preset}', style: hdr),
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => draft = draft.style('清辉默认')),
                              child: const Text('恢复默认样式'),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: QhSpacing.xs,
                          children: [
                            for (final name in draft.styles)
                              ChoiceChip(
                                label: Text(name),
                                selected: draft.preset == name,
                                onSelected: (_) =>
                                    setState(() => draft = draft.style(name)),
                              ),
                          ],
                        ),
                        Card(
                          child: ExpansionTile(
                            title: const Text('调整细节'),
                            children: [
                              options('明暗', 'theme', {
                                'auto': '跟随系统',
                                'light': '浅色',
                                'dark': '深色',
                              }, 'auto'),
                              options('强调色', 'accent', {
                                'auto': '跟随清辉',
                                for (final p in QhPaletteName.values)
                                  p.name: p.label,
                              }, 'auto'),
                              options('字号', 'font', {
                                'small': '小',
                                'normal': '标准',
                                'large': '大',
                              }, 'normal'),
                              if (!draft.private && kind.hasAdd)
                                options('行距', 'density', {
                                  'normal': '标准',
                                  'compact': '紧凑',
                                }, 'normal'),
                              if (!draft.private && kind.isList) ...[
                                toggle('显示时间', 'time', true),
                                toggle('显示优先级', 'priority'),
                                if (kind == DeskKind.today || multi)
                                  toggle('显示清单名称', 'project'),
                                toggle('显示标题栏', 'header', true),
                              ],
                              ListTile(
                                title: Text('背景不透明度 · ${draft.opacity}%'),
                                subtitle: Slider(
                                  value: draft.opacity.toDouble(),
                                  max: 100,
                                  divisions: 20,
                                  label: '${draft.opacity}%',
                                  onChanged: (v) =>
                                      change({'opacity': v.round()}),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(QhSpacing.sm),
                                child: TextFormField(
                                  initialValue: draft.alias,
                                  maxLength: 20,
                                  decoration: const InputDecoration(
                                    labelText: '本机别名',
                                  ),
                                  onChanged: (s) => change({'alias': s.trim()}),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (card != null && !widget.claim) ...[
                          TextButton(
                            onPressed: () => openDeskEditor(
                              context,
                              draft.withValues({'alias': null}),
                            ),
                            child: const Text('按这个样式再添加一张'),
                          ),
                          TextButton(
                            onPressed: () => desktopHelp(
                              context,
                              state.harmony,
                              remove: true,
                            ),
                            child: const Text('如何移除'),
                          ),
                        ],
                        if (card == null)
                          TextButton(
                            onPressed: () =>
                                desktopHelp(context, state.harmony),
                            child: const Text('如何添加'),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(QhSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error.isNotEmpty)
                  Text(
                    error,
                    style: TextStyle(color: QhPalette.of(context).highRed),
                  ),
                FilledButton(
                  onPressed: busy || changed ? null : () => save(size),
                  child: Text(
                    card == null
                        ? (state.harmony ? '前往系统添加' : '添加到桌面')
                        : '保存到这张小组件',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
