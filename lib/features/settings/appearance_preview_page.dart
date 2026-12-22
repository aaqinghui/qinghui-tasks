// Full-screen appearance draft preview. Mounts the real theme and shared
// catalog with synthetic content so rules can be reviewed before applying.
import 'package:qinghui_tasks/design/material.dart';

import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/appearance.dart';

class AppearancePreviewPage extends StatefulWidget {
  const AppearancePreviewPage({
    super.key,
    required this.draft,
    required this.fallbackMode,
    required this.fallbackPalette,
    this.dynamicAccent,
    this.dynamicScheme,
  });

  final AppearanceConfig draft;
  final ThemeMode fallbackMode;
  final QhPaletteName fallbackPalette;
  final Color? dynamicAccent;
  final QhPlatformColorScheme? dynamicScheme;

  @override
  State<AppearancePreviewPage> createState() => _AppearancePreviewPageState();
}

class _AppearancePreviewPageState extends State<AppearancePreviewPage> {
  late String _sceneKey;

  @override
  void initState() {
    super.initState();
    _sceneKey = 'editor';
  }

  @override
  Widget build(BuildContext context) {
    final scene = qhAppearanceCatalog.scenes[_sceneKey]!;
    final page = scene.page;
    final brightness = switch (widget.draft.mode) {
      AppearanceMode.light => Brightness.light,
      AppearanceMode.dark => Brightness.dark,
      _ => MediaQuery.platformBrightnessOf(context),
    };
    final palette = widget.draft.brand == null
        ? widget.fallbackPalette
        : QhPaletteName.values.firstWhere(
            (item) => item.name == widget.draft.brand!.name,
          );
    final resolved = qhAppearanceCatalog.resolveStyle(widget.draft, page: page);
    final accent =
        qhAppearanceAccentColor(resolved.accent) ??
        (widget.dynamicScheme == null ? widget.dynamicAccent : null);
    final previewTheme = brightness == Brightness.dark
        ? QhTheme.dark(
            palette: palette,
            accentColor: accent,
            appearance: widget.draft,
            platformColors: widget.dynamicScheme?.forBrightness(
              Brightness.dark,
            ),
          )
        : QhTheme.light(
            palette: palette,
            accentColor: accent,
            appearance: widget.draft,
            platformColors: widget.dynamicScheme?.forBrightness(
              Brightness.light,
            ),
          );
    final layout = qhAppearanceCatalog.resolveLayout(widget.draft, page: page);
    final order = qhAppearanceCatalog.order(widget.draft, _sceneKey);
    final gap = qhAppearanceCatalog.gapFor(widget.draft, page: page);
    final cardRadius = qhAppearanceCatalog
        .radiusFor(widget.draft, page: page, role: 'card')
        .toDouble();
    final buttonRadius = qhAppearanceCatalog
        .radiusFor(widget.draft, page: page, role: 'button')
        .toDouble();

    return Theme(
      data: previewTheme,
      child: Builder(
        builder: (context) {
          final previewPalette = QhPalette.of(context);
          final previewText = Theme.of(context).textTheme;
          return Scaffold(
            key: const ValueKey('appearance-preview-page'),
            appBar: AppBar(
              title: const Text('预览草稿'),
              leading: BackButton(
                key: const ValueKey('appearance-preview-back'),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            body: ListView(
              padding: const EdgeInsets.all(QhSpacing.md),
              children: [
                DropdownButtonFormField<String>(
                  key: const ValueKey('appearance-preview-scene'),
                  initialValue: _sceneKey,
                  decoration: const InputDecoration(labelText: '预览场景'),
                  items: [
                    for (final entry in qhAppearanceCatalog.scenes.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value.label),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _sceneKey = value);
                  },
                ),
                const SizedBox(height: QhSpacing.sm),
                Wrap(
                  spacing: QhSpacing.xs,
                  runSpacing: QhSpacing.xs,
                  children: [
                    Chip(label: Text('预设 ${widget.draft.preset}')),
                    Chip(label: Text('页面 ${qhAppearanceCatalog.pages[page]}')),
                    Chip(label: Text('圆角 ${buttonRadius.toInt()}')),
                    Chip(label: Text('间距 ${gap.toInt()}')),
                  ],
                ),
                const SizedBox(height: QhSpacing.md),
                Material(
                  color: previewPalette.surface,
                  borderRadius: BorderRadius.circular(cardRadius),
                  child: Padding(
                    padding: EdgeInsets.all(gap.toDouble()),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '示例任务',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        Text(
                          '这是应用外观规则后的真实主题和组件间距。',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: previewPalette.mutedStrong),
                        ),
                        const SizedBox(height: QhSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      buttonRadius,
                                    ),
                                  ),
                                ),
                                onPressed: () {},
                                child: const Text('次操作'),
                              ),
                            ),
                            const SizedBox(width: QhSpacing.xs),
                            Expanded(
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      buttonRadius,
                                    ),
                                  ),
                                ),
                                onPressed: () {},
                                child: const Text('主操作'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: QhSpacing.md),
                Text('区块顺序', style: previewText.titleSmall),
                const SizedBox(height: QhSpacing.xs),
                Wrap(
                  spacing: QhSpacing.xs,
                  runSpacing: QhSpacing.xs,
                  children: [
                    for (var index = 0; index < order.length; index++)
                      Chip(
                        label: Text(
                          '${index + 1}. ${scene.slots[order[index]] ?? order[index]}',
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: QhSpacing.md),
                Text('布局规则', style: previewText.titleSmall),
                const SizedBox(height: QhSpacing.xs),
                for (final entry in layout.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: QhSpacing.xxs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            qhAppearanceCatalog.layouts[entry.key]?.label ??
                                entry.key,
                          ),
                        ),
                        Text(
                          qhAppearanceCatalog.layouts[entry.key]?.choices[entry
                                  .value] ??
                              entry.value,
                          style: TextStyle(color: previewPalette.mutedStrong),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
