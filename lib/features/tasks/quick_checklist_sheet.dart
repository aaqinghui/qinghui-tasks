// Edits the temporary checklist carried by a quick-add draft.
// A cancelled sheet leaves the caller's draft untouched.
part of 'quick_add_sheet.dart';

/// Edits the caller's temporary steps without committing the parent task.
/// Pass a copy of the timestamp map and adopt it only on confirmation.
Future<List<TaskChecklistItem>?> showQuickChecklistSheet(
  BuildContext context, {
  required List<TaskChecklistItem> items,
  required Map<String, DateTime> checkedAt,
}) => showModalBottomSheet<List<TaskChecklistItem>>(
  context: context,
  isScrollControlled: true,
  sheetAnimationStyle: qhSheetMotion(context),
  useSafeArea: true,
  showDragHandle: false,
  builder: (_) => _QuickChecklistSheet(items: items, checkedAt: checkedAt),
);

class _QuickChecklistSheet extends StatefulWidget {
  const _QuickChecklistSheet({required this.items, required this.checkedAt});

  final List<TaskChecklistItem> items;
  final Map<String, DateTime> checkedAt;

  @override
  State<_QuickChecklistSheet> createState() => _QuickChecklistSheetState();
}

class _QuickChecklistSheetState extends State<_QuickChecklistSheet> {
  late List<TaskChecklistItem> _items;
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _items = List.of(widget.items);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    setState(() {
      _items = [
        ..._items,
        TaskChecklistItem(
          id: const Uuid().v4(),
          title: value,
          sortOrder: _items.length,
        ),
      ];
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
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
                  if (_items.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() => _items = []),
                      child: const Text('清空'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(_items),
                    child: const Text('完成'),
                  ),
                ],
              ),
              if (_items.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (var index = 0; index < _items.length; index++)
                        QhDraftCheck(
                          key: ValueKey(_items[index].id),
                          value: _items[index].completed,
                          semanticLabel: _items[index].title,
                          title: TextFormField(
                            key: ValueKey(
                              'quick-checklist-${_items[index].id}',
                            ),
                            initialValue: _items[index].title,
                            style: qhDraftTextStyle(
                              context,
                              _items[index].completed,
                            ),
                            decoration: const InputDecoration(
                              filled: false,
                              isDense: true,
                              border: InputBorder.none,
                            ),
                            onChanged: (value) => setState(() {
                              _items = [
                                for (var i = 0; i < _items.length; i++)
                                  i == index
                                      ? _items[i].copyWith(title: value)
                                      : _items[i],
                              ];
                            }),
                          ),
                          secondary: IconButton(
                            tooltip: '移除待办',
                            onPressed: () => setState(() {
                              _items = [
                                ..._items.sublist(0, index),
                                ..._items.sublist(index + 1),
                              ];
                            }),
                            icon: const Icon(Symbols.close_rounded, size: 18),
                          ),
                          onChanged: (value) => setState(() {
                            widget.checkedAt[_items[index].id] = DateTime.now();
                            _items = [
                              for (var i = 0; i < _items.length; i++)
                                i == index
                                    ? _items[i].copyWith(
                                        completed: value ?? false,
                                      )
                                    : _items[i],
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
                      controller: _controller,
                      decoration: const InputDecoration(hintText: '添加待办步骤'),
                      onSubmitted: (_) => _add(),
                    ),
                  ),
                  const SizedBox(width: QhSpacing.xs),
                  IconButton.filled(
                    tooltip: '添加待办',
                    onPressed: _add,
                    icon: const Icon(Symbols.add_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
