// Appearance settings with immediate display options and an atomic V2 rule
// draft. Imports, edits and previews stay local until 应用 persists the whole
// config through AppPreferences; oversized or invalid text never applies.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../app/system_accent.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_appearance.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/appearance.dart';
import '../../domain/services/appearance_codec.dart';
import 'appearance_preview_page.dart';

final _appearanceCatalog = qhAppearanceCatalog;
final _appearanceCodec = AppearanceCodec(_appearanceCatalog);

class AppearancePage extends ConsumerStatefulWidget {
  const AppearancePage({super.key});

  @override
  ConsumerState<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends ConsumerState<AppearancePage> {
  final _rulesController = TextEditingController();
  late AppearanceConfig _draft;
  bool _initialized = false;
  bool _pageControlsExpanded = false;
  bool _rulesExpanded = false;
  bool _saving = false;
  bool _useImportedBrand = false;
  String? _selectedPage;
  String? _selectedRole;
  String _layoutKey = _appearanceCatalog.layouts.keys.first;
  String? _sceneKey;
  String _feedback = '';
  bool _feedbackError = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _draft = ref.read(appPreferencesProvider).appearance;
  }

  @override
  void dispose() {
    _rulesController.dispose();
    super.dispose();
  }

  void _setFeedback(String value, {bool error = false}) {
    setState(() {
      _feedback = value;
      _feedbackError = error;
    });
  }

  void _changeMode(ThemeMode value) {
    final controller = ref.read(appPreferencesProvider.notifier);
    final mode = switch (value) {
      ThemeMode.system => AppearanceMode.system,
      ThemeMode.light => AppearanceMode.light,
      ThemeMode.dark => AppearanceMode.dark,
    };
    controller.setThemeMode(value);
    setState(() {
      _draft = _draft.copyWith(mode: mode);
      _feedback = '';
    });
  }

  void _changePalette(QhPaletteName value) {
    final controller = ref.read(appPreferencesProvider.notifier);
    final brand = AppearanceBrand.values.firstWhere(
      (item) => item.name == value.name,
    );
    controller.setPalette(value);
    setState(() {
      _draft = _draft.copyWith(brand: brand);
      _useImportedBrand = false;
      _feedback = '';
    });
  }

  void _changeTextSize(QhTextSize value) {
    ref.read(appPreferencesProvider.notifier).setTextSize(value);
    setState(() => _feedback = '');
  }

  void _changeDynamicColor(bool value) {
    ref.read(appPreferencesProvider.notifier).setDynamicColor(value);
    setState(() {
      if (value) _useImportedBrand = false;
      _feedback = '';
    });
  }

  void _exportDraft() {
    _rulesController.text = _appearanceCodec.write(_draft);
    _setFeedback('已生成草稿规则，可以复制。');
  }

  Future<void> _copyDraft() async {
    if (_rulesController.text.trim().isEmpty) {
      _rulesController.text = _appearanceCodec.write(_draft);
    }
    await Clipboard.setData(ClipboardData(text: _rulesController.text));
    if (mounted) _setFeedback('已复制草稿规则。');
  }

  void _importDraft() {
    try {
      final imported = _appearanceCodec.read(_rulesController.text);
      setState(() {
        _draft = imported;
        _useImportedBrand = imported.brand != null;
        if (_selectedPage != null &&
            !_appearanceCatalog.pages.containsKey(_selectedPage)) {
          _selectedPage = null;
        }
        _sceneKey = _firstOrderableScene(_selectedPage);
        _feedback = '规则已载入草稿。';
        _feedbackError = false;
      });
    } on AppearanceFormatException catch (error) {
      _setFeedback(error.message, error: true);
    }
  }

  int? _systemAccent() {
    return ref.read(systemAccentRefreshedProvider) ??
        ref.read(systemAccentColorValueProvider);
  }

  QhPlatformColorScheme? _systemScheme() {
    return ref.read(systemDynamicSchemeRefreshedProvider) ??
        ref.read(systemDynamicSchemeValueProvider);
  }

  bool get _dynamicColorSupported =>
      _systemAccent() != null || _systemScheme() != null;

  Future<void> _apply() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(appPreferencesProvider.notifier)
          .applyAppearance(
            _draft,
            dynamicColorSupported: _dynamicColorSupported,
          );
      if (!mounted) return;
      setState(() {
        _useImportedBrand = false;
        _feedback = '外观已应用。';
        _feedbackError = false;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _feedback = '未能保存外观，请重试。';
        _feedbackError = true;
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openPreview() {
    final systemAccent = _systemAccent();
    final systemScheme = _systemScheme();
    final preferences = ref.read(appPreferencesProvider);
    final useDynamicColor =
        preferences.dynamicColor && !_useImportedBrand && _draft.brand == null;
    final dynamicAccent =
        useDynamicColor && systemScheme == null && systemAccent != null
        ? Color(systemAccent)
        : null;
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AppearancePreviewPage(
          draft: _draft,
          fallbackMode: preferences.themeMode,
          fallbackPalette: preferences.palette,
          dynamicAccent: dynamicAccent,
          dynamicScheme: useDynamicColor ? systemScheme : null,
        ),
      ),
    );
  }

  void _editStyle(AppearanceStyle Function(AppearanceStyle) edit) {
    setState(() {
      _draft = _draft.editLayer(
        _selectedPage,
        (layer) => layer.editStyle(_selectedRole, edit),
      );
    });
  }

  String? _firstOrderableScene(String? page) {
    if (page == null) return null;
    for (final entry in _appearanceCatalog.scenes.entries) {
      if (entry.value.page == page && entry.value.slots.length > 1) {
        return entry.key;
      }
    }
    return null;
  }

  Future<void> _chooseValue<T>({
    required String title,
    required T current,
    required Map<T, String> choices,
    required ValueChanged<T> onSelected,
  }) async {
    final result = await showDialog<({T value})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 384),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final entry in choices.entries)
                  ListTile(
                    title: Text(
                      entry.value,
                      style: TextStyle(
                        fontWeight: entry.key == current
                            ? FontWeight.w700
                            : FontWeight.normal,
                      ),
                    ),
                    trailing: entry.key == current
                        ? const Icon(Symbols.check_rounded)
                        : null,
                    onTap: () =>
                        Navigator.of(dialogContext).pop((value: entry.key)),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('返回'),
          ),
        ],
      ),
    );
    if (result != null && mounted) onSelected(result.value);
  }

  Future<void> _editAccent() async {
    final explicit = _draft.layer(_selectedPage).styleFor(_selectedRole).accent;
    final controller = TextEditingController(text: explicit ?? '');
    String? error;
    final result = await showDialog<({String? value})>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('强调色'),
          content: SizedBox(
            width: 360,
            child: TextField(
              key: const ValueKey('appearance-accent-input'),
              controller: controller,
              maxLength: 7,
              decoration: InputDecoration(
                labelText: '#RRGGBB',
                errorText: error,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop((value: null)),
              child: const Text('恢复继承'),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim().toUpperCase();
                if (!RegExp(r'^#[0-9A-F]{6}$').hasMatch(value)) {
                  setDialogState(() => error = '请输入六位色值');
                  return;
                }
                Navigator.of(dialogContext).pop((value: value));
              },
              child: const Text('设为例外'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result != null && mounted) {
      _editStyle((style) => style.copyWith(accent: result.value));
    }
  }

  void _resetLayout() {
    setState(() {
      _draft = AppearanceConfig(
        preset: _appearanceCatalog.defaultPreset,
        mode: _draft.mode,
        brand: _draft.brand,
      );
      _selectedPage = null;
      _selectedRole = null;
      _sceneKey = null;
      _feedback = '布局已恢复默认，请应用草稿。';
      _feedbackError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(appPreferencesProvider);
    final systemAccent =
        ref.watch(systemAccentRefreshedProvider) ??
        ref.watch(systemAccentColorValueProvider);
    final systemScheme =
        ref.watch(systemDynamicSchemeRefreshedProvider) ??
        ref.watch(systemDynamicSchemeValueProvider);
    final systemDynamicAvailable = systemAccent != null || systemScheme != null;
    final palette = QhPalette.of(context);
    final hasChanges =
        _draft != preferences.appearance ||
        (_useImportedBrand && preferences.dynamicColor);
    final layer = _draft.layer(_selectedPage);
    final explicitStyle = layer.styleFor(_selectedRole);
    final effectiveStyle = _appearanceCatalog.resolveStyle(
      _draft,
      page: _selectedPage,
      role: _selectedRole,
    );
    final effectiveLayout = _appearanceCatalog.resolveLayout(
      _draft,
      page: _selectedPage,
    );
    final orderableScenes = _selectedPage == null
        ? const <String, AppearanceScene>{}
        : {
            for (final entry in _appearanceCatalog.scenes.entries)
              if (entry.value.page == _selectedPage &&
                  entry.value.slots.length > 1)
                entry.key: entry.value,
          };
    final sceneKey = _sceneKey ?? _firstOrderableScene(_selectedPage);
    final scene = sceneKey == null ? null : _appearanceCatalog.scenes[sceneKey];
    final order = sceneKey == null
        ? const <String>[]
        : _appearanceCatalog.order(_draft, sceneKey);
    final layout = _appearanceCatalog.layouts[_layoutKey]!;

    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
          ),
          title: const Text('外观'),
          actions: [
            TextButton(
              key: const ValueKey('appearance-preview'),
              onPressed: _saving ? null : _openPreview,
              child: const Text('预览草稿'),
            ),
            TextButton(
              key: const ValueKey('appearance-apply'),
              onPressed: hasChanges && !_saving ? _apply : null,
              child: Text(_saving ? '应用中…' : '应用'),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(
            QhSpacing.md,
            QhSpacing.xs,
            QhSpacing.md,
            QhSpacing.xxl,
          ),
          children: [
            const QhSettingsSectionTitle('显示'),
            // Card consumes the appearance `card` radius; antiAlias clips
            // ripples and semanticContainer: false keeps rows separate.
            Card(
              clipBehavior: Clip.antiAlias,
              semanticContainer: false,
              child: Padding(
                padding: const EdgeInsets.all(QhSpacing.sm),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('显示模式', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: QhSpacing.xs),
                    QhSettingsChoiceGrid<ThemeMode>(
                      values: ThemeMode.values,
                      selected: preferences.themeMode,
                      labelOf: (value) => switch (value) {
                        ThemeMode.system => '跟随系统',
                        ThemeMode.light => '浅色',
                        ThemeMode.dark => '深色',
                      },
                      onSelected: _changeMode,
                    ),
                    const SizedBox(height: QhSpacing.md),
                    Text('字体大小', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: QhSpacing.xs),
                    QhSettingsChoiceGrid<QhTextSize>(
                      values: QhTextSize.values,
                      selected: preferences.textSize,
                      labelOf: (value) => value.label,
                      onSelected: _changeTextSize,
                    ),
                    const SizedBox(height: QhSpacing.md),
                    Text('品牌配色', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: QhSpacing.xs),
                    QhSettingsChoiceGrid<QhPaletteName>(
                      values: QhPaletteName.values,
                      selected: preferences.dynamicColor
                          ? null
                          : preferences.palette,
                      labelOf: (value) => value.label,
                      maxColumns: 2,
                      leadingBuilder: (value) => Container(
                        width: QhSpacing.lg,
                        height: QhSpacing.lg,
                        decoration: BoxDecoration(
                          color: value.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      onSelected: _changePalette,
                    ),
                    const SizedBox(height: QhSpacing.sm),
                    QhSwitchTile(
                      key: const ValueKey('appearance-dynamic-color'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('动态取色'),
                      subtitle: systemDynamicAvailable
                          ? null
                          : const Text('当前设备不支持系统动态取色'),
                      value: systemDynamicAvailable && preferences.dynamicColor,
                      onChanged: systemDynamicAvailable
                          ? _changeDynamicColor
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            const QhSettingsSectionTitle('自定义'),
            Card(
              clipBehavior: Clip.antiAlias,
              semanticContainer: false,
              child: QhSettingsActionRow(
                icon: Symbols.settings_suggest_rounded,
                title: '页面与控件',
                value: _pageControlsExpanded ? '收起' : '',
                onTap: () => setState(
                  () => _pageControlsExpanded = !_pageControlsExpanded,
                ),
              ),
            ),
            if (_pageControlsExpanded) ...[
              const SizedBox(height: QhSpacing.xs),
              Card(
                clipBehavior: Clip.antiAlias,
                semanticContainer: false,
                child: QhSettingsActionGroup(
                  children: [
                    QhSettingsActionRow(
                      key: const ValueKey('appearance-scope'),
                      icon: Symbols.layers_rounded,
                      title: '作用范围',
                      value: _selectedPage == null
                          ? '全局'
                          : _appearanceCatalog.pages[_selectedPage]!,
                      onTap: () => _chooseValue<String?>(
                        title: '作用范围',
                        current: _selectedPage,
                        choices: {
                          null: '全局',
                          for (final e in _appearanceCatalog.pages.entries)
                            if (e.key != 'widget' ||
                                Theme.of(context).platform !=
                                    TargetPlatform.iOS)
                              e.key: e.value,
                        },
                        onSelected: (value) {
                          if (value == 'widget') {
                            context.push('/settings/widgets');
                            return;
                          }
                          setState(() {
                            _selectedPage = value;
                            _sceneKey = _firstOrderableScene(value);
                          });
                        },
                      ),
                    ),
                    QhSettingsActionRow(
                      key: const ValueKey('appearance-role'),
                      icon: Symbols.widgets_rounded,
                      title: '控件类型',
                      value: _selectedRole == null
                          ? '所有控件'
                          : _appearanceCatalog.roles[_selectedRole]!,
                      onTap: () => _chooseValue<String?>(
                        title: '控件类型',
                        current: _selectedRole,
                        choices: {
                          null: '所有控件',
                          for (final e in _appearanceCatalog.roles.entries)
                            if (e.key != 'widget') e.key: e.value,
                        },
                        onSelected: (value) =>
                            setState(() => _selectedRole = value),
                      ),
                    ),
                    QhSettingsActionRow(
                      key: const ValueKey('appearance-radius'),
                      icon: Symbols.rounded_corner_rounded,
                      title: '圆角',
                      value: explicitStyle.radius?.toString() ?? '继承',
                      onTap: () => _chooseValue<int?>(
                        title: '圆角',
                        current: explicitStyle.radius,
                        choices: {
                          null: '继承',
                          for (var value = 0; value <= 32; value++)
                            value: value.toString(),
                        },
                        onSelected: (value) => _editStyle(
                          (style) => style.copyWith(radius: value),
                        ),
                      ),
                    ),
                    QhSettingsActionRow(
                      key: const ValueKey('appearance-rhythm'),
                      icon: Symbols.format_line_spacing_rounded,
                      title: '间距',
                      value: explicitStyle.rhythm?.label ?? '继承',
                      onTap: () => _chooseValue<AppearanceRhythm?>(
                        title: '间距',
                        current: explicitStyle.rhythm,
                        choices: {
                          null: '继承',
                          for (final value in AppearanceRhythm.values)
                            value: value.label,
                        },
                        onSelected: (value) => _editStyle(
                          (style) => style.copyWith(rhythm: value),
                        ),
                      ),
                    ),
                    QhSettingsActionRow(
                      key: const ValueKey('appearance-accent'),
                      icon: Symbols.palette_rounded,
                      title: '强调色',
                      value:
                          explicitStyle.accent ??
                          (effectiveStyle.accent == null
                              ? '继承'
                              : '继承 · ${effectiveStyle.accent}'),
                      onTap: _editAccent,
                    ),
                    QhSettingsActionRow(
                      key: const ValueKey('appearance-layout-key'),
                      icon: Symbols.view_quilt_rounded,
                      title: '布局项目',
                      value: layout.label,
                      onTap: () => _chooseValue<String>(
                        title: '布局项目',
                        current: _layoutKey,
                        choices: {
                          for (final entry
                              in _appearanceCatalog.layouts.entries)
                            entry.key: entry.value.label,
                        },
                        onSelected: (value) =>
                            setState(() => _layoutKey = value),
                      ),
                    ),
                    QhSettingsActionRow(
                      key: const ValueKey('appearance-layout-value'),
                      icon: Symbols.tune_rounded,
                      title: layout.label,
                      value: layer.layout[_layoutKey] == null
                          ? '继承 · ${layout.choices[effectiveLayout[_layoutKey]]}'
                          : layout.choices[layer.layout[_layoutKey]]!,
                      onTap: () => _chooseValue<String?>(
                        title: layout.label,
                        current: layer.layout[_layoutKey],
                        choices: {null: '继承', ...layout.choices},
                        onSelected: (value) => setState(() {
                          _draft = _draft.editLayer(_selectedPage, (current) {
                            final next = Map<String, String>.of(current.layout);
                            if (value == null) {
                              next.remove(_layoutKey);
                            } else {
                              next[_layoutKey] = value;
                            }
                            return current.copyWith(layout: next);
                          });
                        }),
                      ),
                    ),
                  ],
                ),
              ),
              if (scene != null && sceneKey != null) ...[
                const SizedBox(height: QhSpacing.xs),
                Card(
                  clipBehavior: Clip.antiAlias,
                  semanticContainer: false,
                  child: Padding(
                    padding: const EdgeInsets.all(QhSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '区块顺序',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: QhSpacing.xs),
                        OutlinedButton(
                          key: const ValueKey('appearance-order-scene'),
                          onPressed: () => _chooseValue<String>(
                            title: '区块所属场景',
                            current: sceneKey,
                            choices: {
                              for (final entry in orderableScenes.entries)
                                entry.key: entry.value.label,
                            },
                            onSelected: (value) =>
                                setState(() => _sceneKey = value),
                          ),
                          child: Text(scene.label),
                        ),
                        for (var index = 0; index < order.length; index++)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  scene.slots[order[index]] ?? order[index],
                                ),
                              ),
                              IconButton(
                                tooltip: '上移${scene.slots[order[index]]}',
                                onPressed: index == 0
                                    ? null
                                    : () => setState(() {
                                        final next = List<String>.of(order);
                                        final item = next.removeAt(index);
                                        next.insert(index - 1, item);
                                        _draft = _draft.editLayer(
                                          _selectedPage,
                                          (layer) => layer.copyWith(
                                            orders: {
                                              ...layer.orders,
                                              sceneKey: next,
                                            },
                                          ),
                                        );
                                      }),
                                icon: const Icon(Symbols.arrow_upward_rounded),
                              ),
                              IconButton(
                                tooltip: '下移${scene.slots[order[index]]}',
                                onPressed: index == order.length - 1
                                    ? null
                                    : () => setState(() {
                                        final next = List<String>.of(order);
                                        final item = next.removeAt(index);
                                        next.insert(index + 1, item);
                                        _draft = _draft.editLayer(
                                          _selectedPage,
                                          (layer) => layer.copyWith(
                                            orders: {
                                              ...layer.orders,
                                              sceneKey: next,
                                            },
                                          ),
                                        );
                                      }),
                                icon: const Icon(
                                  Symbols.arrow_downward_rounded,
                                ),
                              ),
                            ],
                          ),
                        TextButton(
                          onPressed: layer.orders.containsKey(sceneKey)
                              ? () => setState(() {
                                  _draft = _draft.editLayer(_selectedPage, (
                                    layer,
                                  ) {
                                    final next = Map<String, List<String>>.of(
                                      layer.orders,
                                    )..remove(sceneKey);
                                    return layer.copyWith(orders: next);
                                  });
                                })
                              : null,
                          child: const Text('恢复区块继承'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.xs),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton(
                    key: const ValueKey('appearance-reset-layout'),
                    onPressed: _resetLayout,
                    child: const Text('恢复布局默认'),
                  ),
                ),
              ),
            ],
            const SizedBox(height: QhSpacing.xs),
            Card(
              clipBehavior: Clip.antiAlias,
              semanticContainer: false,
              child: QhSettingsActionRow(
                icon: Symbols.palette_rounded,
                title: '主题规则',
                value: _rulesExpanded ? '收起' : '导入或导出',
                onTap: () => setState(() => _rulesExpanded = !_rulesExpanded),
              ),
            ),
            if (_rulesExpanded) ...[
              const SizedBox(height: QhSpacing.xs),
              Card(
                clipBehavior: Clip.antiAlias,
                semanticContainer: false,
                child: Padding(
                  padding: const EdgeInsets.all(QhSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        key: const ValueKey('appearance-rules'),
                        controller: _rulesController,
                        minLines: 4,
                        maxLines: 8,
                        style: Theme.of(context).textTheme.bodySmall,
                        decoration: const InputDecoration(
                          labelText: '主题 JSON 或 v1 变量',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: QhSpacing.xs),
                      Wrap(
                        spacing: QhSpacing.xs,
                        runSpacing: QhSpacing.xs,
                        children: [
                          TextButton(
                            key: const ValueKey('appearance-import'),
                            onPressed: _importDraft,
                            child: const Text('导入到草稿'),
                          ),
                          TextButton(
                            key: const ValueKey('appearance-export'),
                            onPressed: _exportDraft,
                            child: const Text('导出草稿'),
                          ),
                          TextButton(
                            key: const ValueKey('appearance-copy'),
                            onPressed: _copyDraft,
                            child: const Text('复制规则'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_feedback.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: QhSpacing.sm),
                child: Text(
                  _feedback,
                  key: const ValueKey('appearance-feedback'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: _feedbackError
                        ? palette.highRed
                        : palette.mutedStrong,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
