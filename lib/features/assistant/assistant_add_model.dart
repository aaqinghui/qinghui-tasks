// Manual model identifier entry and validation.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'assistant_settings_pages.dart';

class _AddModelDialog extends StatefulWidget {
  const _AddModelDialog();

  @override
  State<_AddModelDialog> createState() => _AddModelDialogState();
}

class _AddModelDialogState extends State<_AddModelDialog> {
  final _id = TextEditingController();
  final _name = TextEditingController();
  String _error = '';

  @override
  void dispose() {
    _id.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return AlertDialog(
      title: const Text('添加模型'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _id,
              autofocus: true,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: '模型 ID',
                counterText: '',
              ),
              onChanged: (_) => setState(() => _error = ''),
            ),
            const SizedBox(height: QhSpacing.xs),
            TextField(
              controller: _name,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: '显示名称（可选）',
                counterText: '',
              ),
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.xs),
                child: Text(
                  _error,
                  style: TextStyle(color: palette.highRed, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () {
            final id = _id.text.trim();
            if (id.isEmpty) {
              setState(() => _error = '模型 ID 不能为空');
              return;
            }
            final name = _name.text.trim();
            Navigator.of(context).pop((id, name.isEmpty ? id : name));
          },
          child: const Text('添加'),
        ),
      ],
    );
  }
}
