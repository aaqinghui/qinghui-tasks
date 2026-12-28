// System placement belongs to the launcher. The gallery keeps an add draft
// across cancellation and only offers unbound inventory entries as candidates.
// Settings and desktop edit actions share a single per-instance editor.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import '../../application/desktop_controller.dart';
import '../../data/desktop_store.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/desktop_widget.dart';
import 'desktop_preview.dart';
import 'desktop_editor.dart';

Future<void> openDeskEditor(
  BuildContext context,
  DesktopConfig config, {
  DeskCard? card,
  bool claim = false,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DesktopEditor(initial: config, card: card, claim: claim),
  ),
);

Future<void> desktopHelp(
  BuildContext context,
  bool harmony, {
  bool remove = false,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (ctx) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(QhSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            remove ? '移除小组件' : '如何添加',
            style: Theme.of(ctx).textTheme.titleLarge,
          ),
          const SizedBox(height: QhSpacing.md),
          Text(
            remove
                ? '长按桌面上的小组件，选择「移除」。只移除这张卡片，清单和任务都会保留。'
                : harmony
                ? '长按桌面上的「清辉清单」图标，选择「服务卡片」或「卡片」。选好样式后点「添加到桌面」。'
                : '长按桌面空白处，打开「小组件」或「窗口小工具」，找到「清辉清单」，将需要的样式拖到桌面。',
          ),
          if (!remove)
            const Padding(
              padding: EdgeInsets.only(top: QhSpacing.sm),
              child: Text('添加后回到这里，按桌面上的编号选择刚添加的卡片。'),
            ),
          const SizedBox(height: QhSpacing.md),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('知道了'),
          ),
        ],
      ),
    ),
  ),
);

class DesktopSettings extends ConsumerStatefulWidget {
  const DesktopSettings({super.key});
  @override
  ConsumerState<DesktopSettings> createState() => _DesktopSettingsState();
}

class _DesktopSettingsState extends ConsumerState<DesktopSettings> {
  final gallery = GlobalKey();

  bool resuming = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(desktopControllerProvider.notifier).refresh();
    });
  }

  Future<void> _recognize(DeskCard card) async {
    final state = ref.read(desktopControllerProvider);
    final end = state.identifying == card.id;
    try {
      await ref
          .read(desktopControllerProvider.notifier)
          .identify(card, stop: end, expected: state.identifyId);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('桌面暂未更新，请重试')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(desktopControllerProvider);
    final ctrl = ref.read(desktopControllerProvider.notifier);
    final projection = ref.watch(desktopProjectionProvider);
    final palette = QhPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    final draft = state.draft;
    final cards = state.cards
        .where((card) => !state.candidates.any((e) => e.key == card.id))
        .toList();
    Widget title(String name) => Padding(
      padding: const EdgeInsets.symmetric(vertical: QhSpacing.sm),
      child: Text(name, style: theme.titleMedium),
    );
    Widget tile(DeskCard card) {
      final c = card.config;
      final invalid = c != null && projection.view(c, DateTime.now()).invalid;
      final label = c == null
          ? '待设置'
          : c.private
          ? c.kind.label
          : c.alias.isNotEmpty
          ? c.alias
          : invalid
          ? '来源不可用'
          : c.kind == DeskKind.list
          ? projection.sourceName(c)!
          : c.kind.label;
      return Card(
        child: ListTile(
          key: ValueKey('desktop-${card.id}'),
          leading: large
              ? null
              : SizedBox.square(
                  dimension: QhControl.minTouch,
                  child: c == null
                      ? Icon(deskIcon(card.host.kind))
                      : DesktopPreview(
                          config: c,
                          window: projection.window(c, DateTime.now()),
                          size: card.host.size,
                          host: card.host,
                          mini: true,
                          night:
                              Theme.of(context).brightness == Brightness.dark,
                        ),
                ),
          title: Text('$label · ${card.label}'),
          subtitle: Text(
            [
              if (c == null) card.host.kind.label,
              card.host.size.isEmpty ? '等待桌面确认尺寸' : card.host.size,
              if (c != null) c.private ? '仅数量' : c.preset,
              if (card.pending) '待更新',
            ].join(' · '),
          ),
          onTap: () => openDeskEditor(context, card.initial, card: card),
          trailing: PopupMenuButton<String>(
            tooltip: '更多操作',
            position: PopupMenuPosition.under,
            onSelected: (action) {
              if (action == 'identify') _recognize(card);
              if (action == 'copy' && c != null) {
                openDeskEditor(context, c.withValues({'alias': null}));
              }
              if (action == 'remove') {
                desktopHelp(context, state.harmony, remove: true);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'identify',
                child: Text(state.identifying == card.id ? '结束辨认' : '在桌面辨认'),
              ),
              if (c != null)
                const PopupMenuItem(value: 'copy', child: Text('复制到新卡')),
              const PopupMenuItem(value: 'remove', child: Text('如何移除')),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('桌面小组件'),
        actions: [
          if (cards.length > 2)
            IconButton(
              tooltip: '添加小组件',
              icon: const Icon(Symbols.add_rounded),
              onPressed: () {
                final ctx = gallery.currentContext;
                if (ctx != null) Scrollable.ensureVisible(ctx);
              },
            ),
          IconButton(
            tooltip: '如何添加',
            onPressed: () => desktopHelp(context, state.harmony),
            icon: const Icon(Symbols.help_outline_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: ctrl.refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(QhSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!state.loaded) const LinearProgressIndicator(),
                if (state.error.isNotEmpty || state.message.isNotEmpty)
                  Card(
                    child: ListTile(
                      title: Text(
                        state.error.isNotEmpty ? state.error : state.message,
                      ),
                      trailing:
                          state.error.isNotEmpty ||
                              state.cards.any((e) => e.pending)
                          ? TextButton(
                              onPressed: ctrl.refresh,
                              child: const Text('重试'),
                            )
                          : IconButton(
                              tooltip: '关闭提示',
                              icon: const Icon(Symbols.close_rounded),
                              onPressed: ctrl.clearMessage,
                            ),
                    ),
                  ),
                if (draft != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(QhSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            state.candidates.isEmpty
                                ? '继续添加 · ${draft.kind.label}'
                                : '选择刚添加的卡片',
                            style: theme.titleMedium,
                          ),
                          for (final h in state.candidates)
                            ListTile(
                              leading: Icon(deskIcon(h.kind)),
                              title: Text(
                                '${h.kind.label} · ${state.find(h.key)!.label}',
                              ),
                              subtitle: Text(h.size),
                              onTap: () => openDeskEditor(
                                context,
                                draft,
                                card: state.find(h.key),
                                claim: true,
                              ),
                            ),
                          Wrap(
                            children: [
                              if (state.candidates.isEmpty && state.pin)
                                TextButton(
                                  onPressed: resuming
                                      ? null
                                      : () async {
                                          setState(() => resuming = true);
                                          try {
                                            final opened = await ctrl
                                                .continueAdding();
                                            if (!opened &&
                                                context.mounted &&
                                                ref
                                                    .read(
                                                      desktopControllerProvider,
                                                    )
                                                    .candidates
                                                    .isEmpty &&
                                                ref
                                                        .read(
                                                          desktopControllerProvider,
                                                        )
                                                        .draft !=
                                                    null) {
                                              await desktopHelp(
                                                context,
                                                state.harmony,
                                              );
                                            }
                                          } finally {
                                            if (mounted) {
                                              setState(() => resuming = false);
                                            }
                                          }
                                        },
                                  child: const Text('继续添加'),
                                ),
                              TextButton(
                                onPressed: ctrl.refresh,
                                child: const Text('刷新'),
                              ),
                              TextButton(
                                onPressed: () =>
                                    desktopHelp(context, state.harmony),
                                child: const Text('添加指引'),
                              ),
                              TextButton(
                                onPressed: ctrl.discard,
                                child: const Text('放弃本次添加'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (cards.isNotEmpty) ...[
                  title('已添加到本机'),
                  for (final card in cards) tile(card),
                ],
                KeyedSubtree(
                  key: gallery,
                  child: title(cards.isEmpty ? '选一张放到桌面' : '添加小组件'),
                ),
                LayoutBuilder(
                  builder: (_, box) {
                    final columns =
                        large || box.maxWidth < QhControl.menuMaxWidth
                        ? 1
                        : box.maxWidth > QhControl.drawerWidth * 2
                        ? 3
                        : 2;
                    return Wrap(
                      spacing: QhSpacing.sm,
                      runSpacing: QhSpacing.sm,
                      children: [
                        for (final kind in DeskKind.values)
                          SizedBox(
                            width:
                                (box.maxWidth - (columns - 1) * QhSpacing.sm) /
                                columns,
                            child: Card(
                              margin: EdgeInsets.zero,
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () async {
                                  if (draft != null) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('请先完成或放弃上次添加'),
                                      ),
                                    );
                                    return;
                                  }
                                  await openDeskEditor(
                                    context,
                                    DesktopConfig(kind),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(QhSpacing.sm),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        height:
                                            QhControl.drawerShortcutLargeHeight,
                                        child: DesktopPreview(
                                          config: DesktopConfig(kind),
                                          window: deskExample(kind),
                                          size: kind.sizes(state.harmony).first,
                                          mini: true,
                                        ),
                                      ),
                                      const SizedBox(height: QhSpacing.xs),
                                      Text(kind.label, style: theme.titleSmall),
                                      Text(
                                        kind.sizes(state.harmony).join(' · '),
                                        style: theme.bodySmall?.copyWith(
                                          color: palette.mutedStrong,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
