// Checklist and tag pickers; both keep drafts local until confirmation.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_editor_sheet.dart';

extension _TaskEditorSecondaryPickers on _TaskEditorSheetState {
  Future<void> _showChecklistSheet() async {
    var items = List<TaskChecklistItem>.of(_checklist);
    final addController = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final palette = QhPalette.of(context);
          void addItem() {
            final value = addController.text.trim();
            if (value.isEmpty) return;
            setSheetState(() {
              items = [
                ...items,
                TaskChecklistItem(
                  id: const Uuid().v4(),
                  title: value,
                  sortOrder: items.length,
                ),
              ];
              addController.clear();
            });
          }

          return Material(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(QhRadii.sheet),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.xs,
                  QhSpacing.lg,
                  QhSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: QhSpacing.sm),
                        decoration: BoxDecoration(
                          color: palette.line,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '待办',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            _updateState(() {
                              _checklist = items;
                              _dirty = true;
                            });
                            Navigator.of(context).pop();
                          },
                          child: const Text('完成'),
                        ),
                      ],
                    ),
                    if (items.isNotEmpty)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 260),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (var index = 0; index < items.length; index++)
                              QhDraftCheck(
                                key: ValueKey(items[index].id),
                                value: items[index].completed,
                                title: Text(items[index].title),
                                secondary: IconButton(
                                  tooltip: '移除待办',
                                  onPressed: () => setSheetState(() {
                                    items = [
                                      ...items.sublist(0, index),
                                      ...items.sublist(index + 1),
                                    ];
                                  }),
                                  icon: const Icon(
                                    Symbols.close_rounded,
                                    size: 18,
                                  ),
                                ),
                                onChanged: (value) => setSheetState(() {
                                  items = [
                                    for (var i = 0; i < items.length; i++)
                                      i == index
                                          ? items[i].copyWith(
                                              completed: value ?? false,
                                            )
                                          : items[i],
                                  ];
                                }),
                              ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: addController,
                            decoration: const InputDecoration(
                              hintText: '添加待办步骤',
                            ),
                            onSubmitted: (_) => addItem(),
                          ),
                        ),
                        const SizedBox(width: QhSpacing.xs),
                        IconButton.filled(
                          tooltip: '添加待办',
                          onPressed: addItem,
                          icon: const Icon(Symbols.add_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    addController.dispose();
  }

  Future<void> _showTagPicker() async {
    final organizer = ref.read(organizerControllerProvider);
    final projectTags = organizer.tags
        .where((tag) => tag.projectId == _projectId && !tag.deleted)
        .toList(growable: false);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final palette = QhPalette.of(context);
          bool selected(TaskTag tag) {
            return _labels.contains(tag.id) ||
                _labels.any(
                  (label) => label.toLowerCase() == tag.name.toLowerCase(),
                );
          }

          return Material(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(QhRadii.sheet),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  QhSpacing.lg,
                  QhSpacing.xs,
                  QhSpacing.lg,
                  QhSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: QhSpacing.sm),
                        decoration: BoxDecoration(
                          color: palette.line,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '选择标签',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('完成'),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: QhSpacing.xs,
                      runSpacing: QhSpacing.xs,
                      children: [
                        for (final tag in projectTags)
                          FilterChip(
                            label: Text('#${tag.name}'),
                            selected: selected(tag),
                            onSelected: (value) {
                              setSheetState(() {
                                if (value) {
                                  widget.desktopInput?.selectLabel(
                                    tag.id,
                                    _projectId,
                                  );
                                  _labels = [
                                    ..._labels.where(
                                      (label) =>
                                          label != tag.id &&
                                          label.toLowerCase() !=
                                              tag.name.toLowerCase(),
                                    ),
                                    tag.id,
                                  ];
                                } else {
                                  _labels = _labels
                                      .where(
                                        (label) =>
                                            label != tag.id &&
                                            label.toLowerCase() !=
                                                tag.name.toLowerCase(),
                                      )
                                      .toList();
                                }
                                _dirty = true;
                              });
                            },
                          ),
                        ActionChip(
                          avatar: const Icon(Symbols.add_rounded, size: 16),
                          label: const Text('新建标签'),
                          onPressed: () async {
                            await _addLabel();
                            if (mounted) setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
