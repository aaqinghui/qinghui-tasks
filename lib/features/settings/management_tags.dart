// A project owns its tag search, edit actions and local collapse state.
// The two-row preview measures only enough chips to fill the available space.
// A live provider subscription keeps the search sheet current after edits.
part of 'management_page.dart';

class _TagSection extends ConsumerWidget {
  const _TagSection({required this.collapsed, required this.onToggle});
  final Set<String> collapsed;
  final ValueChanged<String> onToggle;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_tagDataProvider);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.sm,
        QhSpacing.md,
        QhSpacing.xxl,
      ),
      itemCount: data.projects.length,
      separatorBuilder: (_, _) => const SizedBox(height: QhSpacing.sm),
      itemBuilder: (context, i) {
        final project = data.projects[i];
        final tags = data.byProject[project.id] ?? const <TaskTag>[];
        final open = !collapsed.contains(project.id);
        final palette = QhPalette.of(context);
        return QhSectionCard(
          key: ValueKey(project.id),
          margin: EdgeInsets.zero,
          showDividers: false,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    expanded: tags.isEmpty ? null : open,
                    child: InkWell(
                      onTap: tags.isEmpty ? null : () => onToggle(project.id),
                      splashFactory: NoSplash.splashFactory,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: QhSpacing.sm,
                          vertical: QhSpacing.md,
                        ),
                        child: Row(
                          children: [
                            if (tags.isNotEmpty) ...[
                              AnimatedRotation(
                                turns: open ? 0.25 : 0,
                                duration: Duration(
                                  milliseconds:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? 0
                                      : QhMotionMs.standardMs,
                                ),
                                child: Icon(
                                  Symbols.chevron_right_rounded,
                                  color: palette.mutedStrong,
                                ),
                              ),
                              const SizedBox(width: QhSpacing.xxs),
                            ],
                            qhColorDot(project.color),
                            const SizedBox(width: QhSpacing.xs),
                            Flexible(
                              child: Text(
                                project.name,
                                style: Theme.of(context).textTheme.titleMedium,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: QhSpacing.xs),
                            Text(
                              '${tags.length}',
                              semanticsLabel: '${tags.length} 个标签',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: palette.mutedStrong),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '为${project.name}新建标签',
                  onPressed: () => data.edit(context, ref, project),
                  icon: DecoratedBox(
                    decoration: BoxDecoration(
                      color: palette.primarySoft,
                      borderRadius: BorderRadius.circular(QhRadii.icon),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(QhSpacing.xxs),
                      child: Icon(Symbols.add_rounded, color: palette.primary),
                    ),
                  ),
                ),
                const SizedBox(width: QhSpacing.xs),
              ],
            ),
            AnimatedSize(
              duration: Duration(
                milliseconds: MediaQuery.disableAnimationsOf(context)
                    ? 0
                    : QhMotionMs.standardMs,
              ),
              alignment: Alignment.topCenter,
              child: !open || tags.isEmpty
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(
                        QhSpacing.sm,
                        0,
                        QhSpacing.sm,
                        QhSpacing.xs,
                      ),
                      child: _TagCloud(
                        data: data,
                        project: project,
                        tags: tags,
                        preview: true,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

// Search keystrokes only filter the open group. Recount tasks when the
// underlying store changes, and share the index with the management page.
final _tagDataProvider = Provider.autoDispose<_TagData>(_TagData.new);

class _TagData {
  _TagData(Ref ref) {
    final store = ref.watch(taskControllerProvider);
    projects = store.projects.where((p) => !p.archived).toList()
      ..sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp == 0 ? a.name.compareTo(b.name) : cmp;
      });
    final identifiers = <(String, String), String>{};
    for (final tag in ref.watch(organizerControllerProvider).tags) {
      if (tag.deleted) continue;
      (byProject[tag.projectId] ??= []).add(tag);
      identifiers[(tag.projectId, tag.name.toLowerCase())] = tag.id;
    }
    for (final task in store.tasks) {
      for (final id
          in task.labels
              .map((s) => identifiers[(task.projectId, s.toLowerCase())] ?? s)
              .toSet()) {
        usage[id] = (usage[id] ?? 0) + 1;
      }
    }
  }
  late final List<TaskProject> projects;
  final byProject = <String, List<TaskTag>>{};
  final usage = <String, int>{};
  void edit(
    BuildContext context,
    WidgetRef ref,
    TaskProject project, [
    TaskTag? tag,
  ]) {
    showDialog<void>(
      context: context,
      builder: (_) => _TagEditorDialog(
        ref: ref,
        projects: projects,
        initialProjectId: project.id,
        tag: tag,
      ),
    );
  }
}

class _TagCloud extends ConsumerWidget {
  const _TagCloud({
    required this.data,
    required this.project,
    required this.tags,
    this.preview = false,
  });
  final _TagData data;
  final TaskProject project;
  final List<TaskTag> tags;
  final bool preview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = QhPalette.of(context);
    final style = Theme.of(context).textTheme.labelLarge!;
    final scaler = MediaQuery.textScalerOf(context);
    final lineHeight = scaler.scale(style.fontSize!) * (style.height ?? 1.5);
    final height = (lineHeight + QhSpacing.md).clamp(
      QhControl.minTouch,
      double.infinity,
    );
    return LayoutBuilder(
      builder: (ctx, box) {
        final children = <Widget>[];
        var row = 1;
        var used = 0.0;
        for (final tag in tags) {
          final count = data.usage[tag.id] ?? 0;
          final label = '#${tag.name}';
          final measure = TextPainter(
            text: TextSpan(text: '$label  $count', style: style),
            textDirection: Directionality.of(context),
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final width =
              (measure.width.ceilToDouble() + QhSpacing.xl + QhControl.minTouch)
                  .clamp(
                    QhControl.minTouch * 2,
                    box.maxWidth.clamp(QhControl.minTouch * 2, double.infinity),
                  );
          measure.dispose();
          if (used > 0 && used + width > box.maxWidth) {
            row++;
            used = 0;
          }
          if (preview && row > 2) break;
          used += width + QhSpacing.xs;
          final color = colorFromHex(tag.color);
          final tint = Color.alphaBlend(
            color.withValues(alpha: .12),
            palette.surface,
          );
          final ink = Color.lerp(color, palette.ink, .50)!;
          void edit() => data.edit(context, ref, project, tag);
          children.add(
            SizedBox(
              width: width,
              height: height,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    top: QhSpacing.xxs,
                    bottom: QhSpacing.xxs,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tint,
                        borderRadius: BorderRadius.circular(QhRadii.pill),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: '$label，$count 项使用',
                          excludeSemantics: true,
                          onTap: edit,
                          child: InkWell(
                            onTap: edit,
                            splashFactory: NoSplash.splashFactory,
                            borderRadius: BorderRadius.circular(QhRadii.pill),
                            child: SizedBox(
                              height: height,
                              child: Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: QhSpacing.sm,
                                ),
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: style.copyWith(color: ink),
                                      ),
                                    ),
                                    const SizedBox(width: QhSpacing.xs),
                                    Text(
                                      '$count',
                                      style: style.copyWith(color: ink),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      QhMenuButton<bool>(
                        tooltip: '标签更多操作',
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Symbols.more_vert_rounded,
                          size: QhControl.taskCheckMark,
                          color: ink,
                        ),
                        onSelected: (remove) {
                          if (remove) {
                            _confirmDeleteTag(context, ref, tag);
                          } else {
                            edit();
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: false, child: Text('编辑标签')),
                          PopupMenuItem(value: true, child: Text('删除标签')),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              key: ValueKey('tag-cloud-${project.id}'),
              spacing: QhSpacing.xs,
              children: children,
            ),
            if (preview && children.length < tags.length)
              TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useSafeArea: true,
                  isScrollControlled: true,
                  sheetAnimationStyle: qhSheetMotion(context),
                  builder: (_) => _AllTags(project: project),
                ),
                child: Text('查看全部 ${tags.length} 个标签'),
              ),
          ],
        );
      },
    );
  }
}

class _AllTags extends ConsumerStatefulWidget {
  const _AllTags({required this.project});
  final TaskProject project;
  @override
  ConsumerState<_AllTags> createState() => _AllTagsState();
}

class _AllTagsState extends ConsumerState<_AllTags> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(_tagDataProvider);
    final project = widget.project;
    final tags = (data.byProject[project.id] ?? const <TaskTag>[])
        .where((t) => t.name.toLowerCase().contains(query))
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * QhControl.filterHeightRatio,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            QhSpacing.md,
            0,
            QhSpacing.md,
            MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      project.name,
                      style: Theme.of(context).textTheme.titleLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Symbols.close_rounded),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      TextField(
                        decoration: const InputDecoration(
                          hintText: '搜索标签',
                          prefixIcon: Icon(Symbols.search_rounded),
                        ),
                        onChanged: (s) => setState(
                          () => query = s.trim().toLowerCase().replaceFirst(
                            RegExp(r'^#'),
                            '',
                          ),
                        ),
                      ),
                      const SizedBox(height: QhSpacing.sm),
                      if (tags.isEmpty)
                        const Text('没有匹配的标签')
                      else
                        _TagCloud(data: data, project: project, tags: tags),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
