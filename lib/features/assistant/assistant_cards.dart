// Trusted tool-result cards rendered inside the assistant transcript.
// Cards read live task state where possible and keep external calendar events
// read-only; unknown card data falls back before reaching this renderer.
part of 'assistant_page.dart';

// Consume malformed markers too, but only resolve a known host reference.
final _agentCardPlaceholder = RegExp(r'\[\[qh-card:([^\[\]\r\n]*)\]\]');
final _agentCardIncomplete = RegExp(r'\[\[qh-card:[^\]]*\]?$');

typedef _AgentCardEntry = ({AgentToolCallView call, AgentCardView card});

// Build in transcript order, independently of which rows ListView mounts.
// A new user message or an archived/live boundary starts a fresh namespace.
// Only references already supplied by the host can be used in a reply.
List<Map<String, _AgentCardEntry>> _replyCards(
  List<AgentChatMessage> messages, {
  required int archiveLength,
}) {
  final rows = <Map<String, _AgentCardEntry>>[];
  final available = <String, _AgentCardEntry>{};
  for (final (index, message) in messages.indexed) {
    if (index == archiveLength || message.user) available.clear();
    if (message.user) {
      rows.add(const {});
      continue;
    }
    for (final call in message.toolCalls) {
      final card = call.card;
      if (card == null || card.ref.isEmpty) continue;
      available[card.ref] = (call: call, card: card);
    }
    if (available.isEmpty || !message.text.contains('[[qh-card:')) {
      rows.add(const {});
      continue;
    }
    final referenced = <String, _AgentCardEntry>{};
    for (final match in _agentCardPlaceholder.allMatches(message.text)) {
      final ref = match.group(1)!;
      final entry = available.remove(ref);
      if (entry != null) referenced[ref] = entry;
    }
    rows.add(referenced);
  }
  return rows;
}

class _AssistantReplyBody extends StatelessWidget {
  const _AssistantReplyBody({
    required this.message,
    required this.markdown,
    required this.cardLookup,
  });

  final AgentChatMessage message;
  final AgentMarkdownDocument? markdown;
  final Map<String, _AgentCardEntry> cardLookup;

  @override
  Widget build(BuildContext context) {
    final rendered = <String>{};
    final children = <Widget>[];
    if (markdown != null && markdown!.blocks.isNotEmpty) {
      final pending = <Map<String, dynamic>>[];
      void flush() {
        if (pending.isEmpty) return;
        children.add(
          AgentMarkdownBody(
            document: AgentMarkdownDocument(
              id: message.id,
              blocks: List<Map<String, dynamic>>.from(pending),
            ),
            fallbackText: '',
            selectable: false,
          ),
        );
        pending.clear();
      }

      for (final block in markdown!.blocks) {
        final standalone = _standaloneCardRef(block);
        if (standalone != null) {
          flush();
          final entry = cardLookup[standalone];
          if (entry != null && rendered.add(standalone)) {
            children.add(_AgentCardSurface(call: entry.call, card: entry.card));
          }
          continue;
        }
        final refs = <String>[];
        pending.add(_sanitizeCardBlock(block, refs));
        if (refs.isNotEmpty) {
          flush();
          for (final ref in refs) {
            final entry = cardLookup[ref];
            if (entry != null && rendered.add(ref)) {
              children.add(
                _AgentCardSurface(call: entry.call, card: entry.card),
              );
            }
          }
        }
      }
      flush();
      if (markdown!.truncated) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: QhSpacing.xs),
            child: Text(
              '内容较长，仅显示前面部分。',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: QhPalette.of(context).mutedStrong,
              ),
            ),
          ),
        );
      }
    } else {
      _appendPlainTextWithCards(message.text, cardLookup, rendered, children);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

void _appendPlainTextWithCards(
  String text,
  Map<String, _AgentCardEntry> cardLookup,
  Set<String> rendered,
  List<Widget> children,
) {
  var cursor = 0;
  for (final match in _agentCardPlaceholder.allMatches(text)) {
    final before = text.substring(cursor, match.start);
    if (before.isNotEmpty) {
      children.add(
        AgentMarkdownBody(
          document: null,
          fallbackText: before,
          selectable: false,
        ),
      );
    }
    final ref = match.group(1)!;
    final entry = cardLookup[ref];
    if (entry != null && rendered.add(ref)) {
      children.add(_AgentCardSurface(call: entry.call, card: entry.card));
    }
    cursor = match.end;
  }
  final tail = _agentCardIncomplete.hasMatch(text.substring(cursor))
      ? text.substring(cursor).replaceFirst(_agentCardIncomplete, '')
      : text.substring(cursor);
  if (tail.isNotEmpty) {
    children.add(
      AgentMarkdownBody(document: null, fallbackText: tail, selectable: false),
    );
  }
}

String? _standaloneCardRef(Map<String, dynamic> block) {
  if (block['kind'] != 'paragraph') return null;
  final inlines = block['inlines'];
  if (inlines is! List || inlines.length != 1) return null;
  final inline = inlines.first;
  if (inline is! Map || inline['kind'] != 'text') return null;
  final text = inline['text'] as String? ?? '';
  return RegExp(
    r'^\s*\[\[qh-card:([A-Za-z0-9_-]+)\]\]\s*$',
  ).firstMatch(text)?.group(1);
}

Map<String, dynamic> _sanitizeCardBlock(
  Map<String, dynamic> block,
  List<String> refs,
) {
  if (block['kind'] == 'code') return Map<String, dynamic>.from(block);
  return _sanitizeCardValue(block, refs) as Map<String, dynamic>;
}

Object? _sanitizeCardValue(Object? value, List<String> refs) {
  if (value is String) {
    var result = value.replaceAllMapped(_agentCardPlaceholder, (match) {
      refs.add(match.group(1)!);
      return '';
    });
    result = result.replaceFirst(_agentCardIncomplete, '');
    return result;
  }
  if (value is List) {
    return [for (final item in value) _sanitizeCardValue(item, refs)];
  }
  if (value is Map) {
    if (value['kind'] == 'code') {
      return Map<String, dynamic>.from(value);
    }
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      result[entry.key.toString()] = _sanitizeCardValue(entry.value, refs);
    }
    return result;
  }
  return value;
}

String _stripCardPlaceholders(String value) {
  return value
      .replaceAll(_agentCardPlaceholder, '')
      .replaceFirst(_agentCardIncomplete, '');
}

class _AgentCardSurface extends ConsumerWidget {
  const _AgentCardSurface({required this.call, required this.card});

  final AgentToolCallView call;
  final AgentCardView card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    switch (card.kind) {
      case 'task_collection':
        return _TaskCollectionCard(
          key: PageStorageKey(
            'agent-card-${card.ref.isNotEmpty ? card.ref : call.callId}',
          ),
          card: card,
        );
      case 'batch_result':
        return _BatchResultCard(
          key: PageStorageKey(
            'agent-card-${card.ref.isNotEmpty ? card.ref : call.callId}',
          ),
          call: call,
          card: card,
        );
      case 'matrix_preview':
        final host = ref.read(agentHostControllerProvider.notifier);
        final state = ref.watch(agentHostControllerProvider);
        final preview = host.matrixProposal(card.ref);
        return _SummaryResultCard(
          card: card,
          actions: preview == null
              ? null
              : Wrap(
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: state.approval != null
                          ? null
                          : () {
                              final live = host.matrixProposal(card.ref);
                              if (live == null) {
                                showQhMessage(
                                  ScaffoldMessenger.of(context),
                                  '试算已过期，请重新预览',
                                );
                                return;
                              }
                              inspectMatrixProposal(context, live);
                            },
                      child: const Text('查看变化'),
                    ),
                    if (preview.writable && !preview.restore)
                      TextButton(
                        onPressed: state.awaiting || state.approval != null
                            ? null
                            : () {
                                final live = host.matrixProposal(card.ref);
                                if (live == null) {
                                  showQhMessage(
                                    ScaffoldMessenger.of(context),
                                    '试算已过期，请重新预览',
                                  );
                                  return;
                                }
                                host.takeMatrixDraft(live.ref);
                                openMatrixRules(
                                  context,
                                  ref,
                                  draft: live.profile,
                                );
                              },
                        child: const Text('手动调整'),
                      ),
                    if (preview.writable &&
                        AgentToolCatalog.permitted(
                          preview.tool,
                          state.settings.enabledTools,
                        ))
                      FilledButton(
                        onPressed: state.awaiting || state.approval != null
                            ? null
                            : () => host.requestMatrixApproval(card.ref),
                        child: Text(preview.action),
                      ),
                  ],
                ),
        );
      case 'matrix_result':
      case 'summary':
        return _SummaryResultCard(card: card);
      case 'task_result':
        final task = card.tasks.firstOrNull;
        if (task == null) return const SizedBox.shrink();
        return _TaskResultCard(
          call: call,
          result: AgentTaskResultView(
            taskId: task.taskId,
            title: task.title,
            dueDate: task.dueDate,
            dueTime: task.dueTime,
            projectId: task.projectId,
            completed: task.completed,
            deleted: task.deleted,
            readOnly: task.readOnly,
            sourceName: task.sourceName,
          ),
          palette: QhPalette.of(context),
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _TaskCollectionCard extends ConsumerStatefulWidget {
  const _TaskCollectionCard({super.key, required this.card});

  final AgentCardView card;

  @override
  ConsumerState<_TaskCollectionCard> createState() =>
      _TaskCollectionCardState();
}

class _TaskCollectionCardState extends ConsumerState<_TaskCollectionCard> {
  bool _expanded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stored = PageStorage.maybeOf(context)?.readState(context);
    if (stored is bool) _expanded = stored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final store = ref.watch(taskControllerProvider);
    final groups = _taskCollectionGroups(widget.card.tasks);
    final collapsedCount = 6;
    final allCount =
        widget.card.tasks.length + widget.card.externalEvents.length;
    final events = widget.card.externalEvents;
    final previewEvents = allCount <= collapsedCount
        ? events.length
        : events.length.clamp(0, 3);
    final taskSlots = allCount <= collapsedCount
        ? widget.card.tasks.length
        : collapsedCount - previewEvents;
    List<Widget> taskRows(bool extra) {
      var left = taskSlots;
      final rows = <Widget>[];
      for (final group in groups) {
        final tasks = extra ? group.tasks.skip(left) : group.tasks.take(left);
        if (tasks.isNotEmpty) {
          // A group split at the preview boundary needs its heading only once.
          if (!extra || left == 0) {
            rows.add(
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.sm),
                child: Text(
                  group.label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: palette.mutedStrong,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          }
          for (final task in tasks) {
            rows.add(
              _AgentTaskCardRow(
                task: task,
                liveTasks: store.tasks,
                trash: store.trash,
                projectName: _agentTaskProjectName(store, task),
              ),
            );
          }
        }
        left = (left - group.tasks.length).clamp(0, taskSlots);
      }
      return rows;
    }

    return _agentCardFrame(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AgentCardHeader(
            icon: Symbols.fact_check_rounded,
            title: widget.card.title,
            subtitle: widget.card.subtitle,
            trailing: allCount == 0 ? null : '共 $allCount 项',
          ),
          if (widget.card.tasks.isEmpty &&
              widget.card.externalEvents.isEmpty &&
              widget.card.facts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.sm),
              child: Text(
                '没有找到匹配的内容',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
              ),
            ),
          ...taskRows(false),
          if (widget.card.tasks.length > taskSlots)
            _AgentExtraRows(expanded: _expanded, rows: () => taskRows(true)),
          if (events.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.md),
              child: Row(
                children: [
                  Text(
                    '外部日程',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: palette.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: QhSpacing.xs),
                  _AgentCardPill(
                    label: '只读',
                    color: palette.mutedStrong,
                    background: palette.canvas,
                  ),
                ],
              ),
            ),
            for (final event in events.take(previewEvents))
              _AgentExternalEventRow(event: event),
            if (events.length > previewEvents)
              _AgentExtraRows(
                expanded: _expanded,
                rows: () => [
                  for (final event in events.skip(previewEvents))
                    _AgentExternalEventRow(event: event),
                ],
              ),
          ],
          for (final fact in widget.card.facts)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.xs),
              child: Text(
                '${fact.label}：${fact.value}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
              ),
            ),
          if (allCount > collapsedCount)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  setState(() => _expanded = !_expanded);
                  PageStorage.maybeOf(context)?.writeState(context, _expanded);
                },
                child: Text(_expanded ? '收起' : '显示全部 $allCount 项'),
              ),
            ),
          if (widget.card.truncated)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.xs),
              child: Text(
                '结果已截断，仅展示本次返回的内容。',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: palette.muted),
              ),
            ),
        ],
      ),
    );
  }
}

class _BatchResultCard extends ConsumerStatefulWidget {
  const _BatchResultCard({super.key, required this.call, required this.card});

  final AgentToolCallView call;
  final AgentCardView card;

  @override
  ConsumerState<_BatchResultCard> createState() => _BatchResultCardState();
}

class _BatchResultCardState extends ConsumerState<_BatchResultCard> {
  bool _expanded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stored = PageStorage.maybeOf(context)?.readState(context);
    if (stored is bool) _expanded = stored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final store = ref.watch(taskControllerProvider);
    final tasks = widget.card.tasks;
    final failures = widget.card.failures;
    Widget taskRow(AgentCardTask task) => _AgentTaskCardRow(
      task: task,
      liveTasks: store.tasks,
      trash: store.trash,
      projectName: _agentTaskProjectName(store, task),
    );
    Widget errorRow(String message) => Padding(
      padding: const EdgeInsets.only(top: QhSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Symbols.error_rounded,
            size: QhSpacing.editorDocument,
            color: palette.highRed,
          ),
          const SizedBox(width: QhSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
            ),
          ),
        ],
      ),
    );
    return _agentCardFrame(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AgentCardHeader(
            icon: Symbols.task_alt_rounded,
            title: widget.card.title,
            subtitle: widget.card.subtitle,
          ),
          const SizedBox(height: QhSpacing.sm),
          Wrap(
            spacing: QhSpacing.xs,
            runSpacing: QhSpacing.xs,
            children: [
              for (final fact in widget.card.facts)
                _AgentCardPill(
                  label: '${fact.label} ${fact.value}',
                  color: fact.label == '失败' && fact.value != '0 项'
                      ? palette.highRed
                      : palette.green,
                  background: fact.label == '失败' && fact.value != '0 项'
                      ? palette.redSoft
                      : palette.greenSoft,
                ),
            ],
          ),
          for (final task in tasks.take(5)) taskRow(task),
          if (tasks.length > 5)
            _AgentExtraRows(
              expanded: _expanded,
              rows: () => [for (final task in tasks.skip(5)) taskRow(task)],
            ),
          for (final f in failures.take(3)) errorRow('${f.title}：${f.message}'),
          if (failures.length > 3)
            _AgentExtraRows(
              expanded: _expanded,
              rows: () => [
                for (final f in failures.skip(3))
                  errorRow('${f.title}：${f.message}'),
              ],
            ),
          if (widget.card.tasks.length > 5 || widget.card.failures.length > 3)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () {
                  setState(() => _expanded = !_expanded);
                  PageStorage.maybeOf(context)?.writeState(context, _expanded);
                },
                child: Text(_expanded ? '收起' : '展开全部结果'),
              ),
            ),
          if (widget.card.truncated)
            Text(
              '批量结果已截断。',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: palette.muted),
            ),
        ],
      ),
    );
  }
}

class _SummaryResultCard extends StatelessWidget {
  const _SummaryResultCard({required this.card, this.actions});
  final Widget? actions;

  final AgentCardView card;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return _agentCardFrame(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AgentCardHeader(
            icon: Symbols.info_rounded,
            title: card.title,
            subtitle: card.subtitle,
          ),
          for (final fact in card.facts)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.xs),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      fact.label,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: palette.muted),
                    ),
                  ),
                  Text(
                    fact.value,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
            ),
          ?actions,
        ],
      ),
    );
  }
}

class _AgentCardHeader extends StatelessWidget {
  const _AgentCardHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: QhControl.settingsIconTile,
          height: QhControl.settingsIconTile,
          decoration: BoxDecoration(
            color: palette.primarySoft,
            borderRadius: BorderRadius.circular(QhRadii.icon),
          ),
          child: Icon(icon, size: 19, color: palette.primary),
        ),
        const SizedBox(width: QhSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              if (subtitle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    subtitle,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                  ),
                ),
            ],
          ),
        ),
        if (trailing != null)
          Padding(
            padding: const EdgeInsets.only(left: QhSpacing.xs),
            child: Text(
              trailing!,
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: palette.muted),
            ),
          ),
      ],
    );
  }
}

class _AgentTaskCardRow extends ConsumerWidget {
  const _AgentTaskCardRow({
    required this.task,
    required this.liveTasks,
    required this.trash,
    required this.projectName,
  });

  final AgentCardTask task;
  final List<Task> liveTasks;
  final List<Task> trash;
  final String projectName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = QhPalette.of(context);
    Task? live;
    for (final candidate in [...liveTasks, ...trash]) {
      if (candidate.id == task.taskId) {
        live = candidate;
        break;
      }
    }
    final deleted = task.deleted || (live?.deleted == true);
    final title = live == null
        ? task.title
        : live.title.trim().isEmpty
        ? task.title
        : live.title;
    final schedule = _agentTaskSchedule(task);
    final meta = [
      if (schedule.isNotEmpty) schedule,
      if (projectName.isNotEmpty) projectName,
      if (task.tags.isNotEmpty) task.tags.take(2).join('、'),
      if (task.checklistOpen > 0) '${task.checklistOpen} 个未完成清单项',
    ].join(' · ');
    final interactive =
        task.taskId.isNotEmpty && !deleted && !task.readOnly && live != null;
    Widget row(Animation<double>? pressure) => Padding(
      padding: const EdgeInsets.only(top: QhSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: QhSpacing.xs,
            height: QhSpacing.xs,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: deleted
                  ? palette.muted
                  : task.completed
                  ? palette.green
                  : schedule.startsWith('已逾期')
                  ? palette.amber
                  : palette.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: QhSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (deleted || meta.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      deleted ? '已移到最近删除' : meta,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: palette.mutedStrong,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (interactive)
            _AgentArrow(pressure: pressure!, size: QhControl.settingArrowSize),
        ],
      ),
    );
    if (!interactive) return row(null);
    return _AgentEditTarget(
      key: ValueKey(task.taskId),
      taskId: task.taskId,
      builder: row,
    );
  }
}

class _AgentExtraRows extends StatelessWidget {
  const _AgentExtraRows({required this.expanded, required this.rows});
  final bool expanded;
  final List<Widget> Function() rows;
  @override
  Widget build(BuildContext context) => QhGroupReveal(
    expanded: expanded,
    child: Builder(
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows(),
      ),
    ),
  );
}

class _AgentArrow extends StatelessWidget {
  const _AgentArrow({required this.pressure, this.size});
  final Animation<double> pressure;
  final double? size;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: pressure,
    child: Icon(
      Symbols.chevron_right_rounded,
      size: size,
      color: QhPalette.of(context).mutedStrong,
    ),
    builder: (_, child) => Transform.translate(
      transformHitTests: false,
      offset: Offset(
        pressure.value *
            QhControl.settingArrowTravel *
            (Directionality.of(context) == TextDirection.rtl ? -1 : 1),
        0,
      ),
      child: child,
    ),
  );
}

class _AgentEditTarget extends ConsumerStatefulWidget {
  const _AgentEditTarget({
    super.key,
    required this.taskId,
    required this.builder,
  });
  final String taskId;
  final Widget Function(Animation<double>) builder;
  @override
  ConsumerState<_AgentEditTarget> createState() => _AgentEditTargetState();
}

class _AgentEditTargetState extends ConsumerState<_AgentEditTarget> {
  QhArrivalSignal? _saved;
  Future<void> _edit() async {
    final scope = TaskActionScope(
      ProviderScope.containerOf(context, listen: false),
    );
    final id = widget.taskId;
    final before = scope.repository.findById(id);
    final saved = await showTaskEditor(context, id);
    if (!mounted || !scope.current || widget.taskId != id) return;
    ref.read(taskControllerProvider.notifier).refresh();
    // The sheet can also return true after a no-op. A result card must not
    // signal a write for a cancel, unchanged draft or workspace switch.
    if (saved != true || before == null) return;
    final after = scope.repository.findById(id);
    if (after == null ||
        after.deleted ||
        after.purged ||
        before.version == after.version) {
      return;
    }
    setState(() => _saved = QhArrivalSignal());
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return QhArrival(
      signal: _saved,
      paintKey: ValueKey('agent-arrival-${widget.taskId}'),
      color: palette.green,
      radius: QhRadii.sm,
      child: QhLocalPress(
        radius: BorderRadius.circular(QhRadii.sm),
        highlightColor: palette.primarySoft,
        onTap: _edit,
        builder: widget.builder,
      ),
    );
  }
}

class _AgentExternalEventRow extends StatelessWidget {
  const _AgentExternalEventRow({required this.event});

  final AgentCardExternalEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final schedule = [
      event.startDate,
      if (event.startTime.isNotEmpty) event.startTime,
      if (!event.allDay &&
          event.endDate.isNotEmpty &&
          event.endDate != event.startDate)
        '至 ${event.endDate}',
    ].where((part) => part.isNotEmpty).join(' ');
    final meta = [
      if (schedule.isNotEmpty) schedule,
      if (event.calendarName.isNotEmpty) event.calendarName,
      if (event.location.isNotEmpty) event.location,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: QhSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Symbols.event_rounded,
            size: QhSpacing.editorDocument,
            color: palette.mutedStrong,
          ),
          const SizedBox(width: QhSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title.isEmpty ? '外部日程' : event.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (meta.isNotEmpty)
                  Text(
                    meta,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AgentCardPill extends StatelessWidget {
  const _AgentCardPill({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: QhSpacing.xs,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(QhRadii.pill),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

Widget _agentCardFrame(BuildContext context, {required Widget child}) {
  final palette = QhPalette.of(context);
  final baseShape = Theme.of(context).cardTheme.shape;
  final shape = baseShape is RoundedRectangleBorder
      ? baseShape.copyWith(side: BorderSide(color: palette.line))
      : RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(QhRadii.section),
          side: BorderSide(color: palette.line),
        );
  return Padding(
    padding: const EdgeInsets.only(top: QhSpacing.xs, bottom: 2),
    child: Card(
      shape: shape,
      child: Padding(padding: const EdgeInsets.all(QhSpacing.sm), child: child),
    ),
  );
}

List<({String label, List<AgentCardTask> tasks})> _taskCollectionGroups(
  List<AgentCardTask> tasks,
) {
  final today = _isoLocalDate(DateTime.now());
  final buckets = <String, List<AgentCardTask>>{
    '已逾期': [],
    '今天': [],
    '未到期': [],
    '无日期': [],
    '已完成': [],
    '最近删除': [],
  };
  for (final task in tasks) {
    final label = task.deleted
        ? '最近删除'
        : task.completed
        ? '已完成'
        : task.dueDate.isEmpty
        ? '无日期'
        : task.dueDate.compareTo(today) < 0
        ? '已逾期'
        : task.dueDate == today
        ? '今天'
        : '未到期';
    buckets[label]!.add(task);
  }
  return [
    for (final entry in buckets.entries)
      if (entry.value.isNotEmpty) (label: entry.key, tasks: entry.value),
  ];
}

String _agentTaskSchedule(AgentCardTask task) {
  if (task.completed) {
    final completedAt = DateTime.tryParse(task.completedAt)?.toLocal();
    if (completedAt != null) {
      return '完成于 ${completedAt.month}月${completedAt.day}日';
    }
    if (task.completedOccurrenceDates.isNotEmpty) {
      return '完成于 ${task.completedOccurrenceDates.first}';
    }
  }
  if (task.dueDate.isEmpty) return '';
  final due = task.dueTime.isEmpty
      ? '${task.dueDate} · 全天'
      : '${task.dueDate} ${task.dueTime}';
  final today = _isoLocalDate(DateTime.now());
  return task.dueDate.compareTo(today) < 0 && !task.completed
      ? '已逾期 · $due'
      : due;
}

String _isoLocalDate(DateTime value) {
  String two(int number) => number.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)}';
}

String _agentTaskProjectName(TaskStoreState store, AgentCardTask task) {
  if (task.projectId.isEmpty) return '';
  return store.project(task.projectId).name.trim();
}
