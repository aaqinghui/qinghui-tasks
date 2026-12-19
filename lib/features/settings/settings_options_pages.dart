import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../app/system_accent.dart';
import '../../application/navigation_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';

class AppearancePage extends ConsumerStatefulWidget {
  const AppearancePage({super.key});

  @override
  ConsumerState<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends ConsumerState<AppearancePage> {
  final _rulesController = TextEditingController();
  bool _pageControlsExpanded = false;
  bool _rulesExpanded = false;
  _AppearanceDraft? _draft;
  String _feedback = '';
  bool _feedbackError = false;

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

  String _encode(AppPreferences preferences) {
    return const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'themeMode': preferences.themeMode.name,
      'palette': preferences.palette.name,
      'textSize': preferences.textSize.name,
      'dynamicColor': preferences.dynamicColor,
    });
  }

  void _export() {
    final preferences = ref.read(appPreferencesProvider);
    _rulesController.text = _encode(preferences);
    _setFeedback('已生成草稿规则，可以复制。');
  }

  void _importDraft() {
    try {
      final decoded = jsonDecode(_rulesController.text);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('主题规则必须是 JSON 对象');
      }
      final mode = ThemeMode.values.firstWhere(
        (item) => item.name == decoded['themeMode'],
        orElse: () => throw const FormatException('未知显示模式'),
      );
      final palette = QhPaletteName.values.firstWhere(
        (item) => item.name == decoded['palette'],
        orElse: () => throw const FormatException('未知品牌配色'),
      );
      final textSize = QhTextSize.values.firstWhere(
        (item) => item.name == decoded['textSize'],
        orElse: () => throw const FormatException('未知字体大小'),
      );
      final dynamicColor = decoded['dynamicColor'];
      if (dynamicColor is! bool) {
        throw const FormatException('动态取色必须为布尔值');
      }
      setState(() {
        _draft = _AppearanceDraft(
          themeMode: mode,
          palette: palette,
          textSize: textSize,
          dynamicColor: dynamicColor,
        );
      });
      _setFeedback('规则已载入草稿。');
    } on FormatException catch (error) {
      _setFeedback(error.message, error: true);
    } on JsonUnsupportedObjectError {
      _setFeedback('无法解析主题规则。', error: true);
    }
  }

  void _applyDraft() {
    final draft = _draft;
    if (draft == null) return;
    final systemAccentAvailable =
        (ref.read(systemAccentRefreshedProvider) ??
            ref.read(systemAccentColorValueProvider)) !=
        null;
    final controller = ref.read(appPreferencesProvider.notifier);
    controller
      ..setThemeMode(draft.themeMode)
      ..setPalette(draft.palette)
      ..setTextSize(draft.textSize)
      ..setDynamicColor(draft.dynamicColor && systemAccentAvailable);
    setState(() => _draft = null);
    _setFeedback('外观已应用。');
  }

  Future<void> _copyRules() async {
    await Clipboard.setData(ClipboardData(text: _rulesController.text));
    if (!mounted) return;
    _setFeedback('已复制草稿规则。');
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(appPreferencesProvider);
    final systemAccentAvailable =
        (ref.watch(systemAccentRefreshedProvider) ??
            ref.watch(systemAccentColorValueProvider)) !=
        null;
    final controller = ref.read(appPreferencesProvider.notifier);
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('外观'),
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
          QhSettingsSurface(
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
                  onSelected: controller.setThemeMode,
                ),
                const SizedBox(height: QhSpacing.md),
                Text('字体大小', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: QhSpacing.xs),
                QhSettingsChoiceGrid<QhTextSize>(
                  values: QhTextSize.values,
                  selected: preferences.textSize,
                  labelOf: (value) => value.label,
                  onSelected: controller.setTextSize,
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
                  onSelected: controller.setPalette,
                ),
                const SizedBox(height: QhSpacing.sm),
                SwitchListTile(
                  key: const ValueKey('appearance-dynamic-color'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('动态取色'),
                  subtitle: systemAccentAvailable
                      ? null
                      : const Text('当前设备不支持系统动态取色'),
                  value: systemAccentAvailable && preferences.dynamicColor,
                  onChanged: systemAccentAvailable
                      ? controller.setDynamicColor
                      : null,
                ),
              ],
            ),
          ),
          const QhSettingsSectionTitle('自定义'),
          QhSettingsSurface(
            child: QhSettingsActionRow(
              icon: Symbols.settings_suggest_rounded,
              title: '页面与控件',
              value: _pageControlsExpanded ? '收起' : '',
              onTap: () => setState(
                () => _pageControlsExpanded = !_pageControlsExpanded,
              ),
            ),
          ),
          if (_pageControlsExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.md,
                0,
                QhSpacing.md,
                QhSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '当前使用统一的清辉组件和自适应布局；外观显示设置会立即保存，并同步到所有页面。',
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: palette.mutedStrong),
                  ),
                  const SizedBox(height: QhSpacing.xs),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton(
                      onPressed: () {
                        controller
                          ..setThemeMode(ThemeMode.system)
                          ..setPalette(QhPaletteName.qinghui)
                          ..setTextSize(QhTextSize.standard)
                          ..setDynamicColor(false);
                        _setFeedback('外观已恢复默认。');
                      },
                      child: const Text('恢复显示默认'),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: QhSpacing.xxs),
          QhSettingsSurface(
            child: QhSettingsActionRow(
              icon: Symbols.palette_rounded,
              title: '主题规则',
              value: _rulesExpanded ? '收起' : '导入或导出',
              onTap: () => setState(() => _rulesExpanded = !_rulesExpanded),
            ),
          ),
          if (_rulesExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                QhSpacing.sm,
                0,
                QhSpacing.sm,
                QhSpacing.sm,
              ),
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
                      labelText: '主题 JSON',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: QhSpacing.xs),
                  Wrap(
                    spacing: QhSpacing.xs,
                    runSpacing: QhSpacing.xs,
                    children: [
                      TextButton(
                        onPressed: _importDraft,
                        child: const Text('导入到草稿'),
                      ),
                      TextButton(onPressed: _export, child: const Text('导出草稿')),
                      TextButton(
                        onPressed: _copyRules,
                        child: const Text('复制规则'),
                      ),
                    ],
                  ),
                  if (_draft != null) ...[
                    const SizedBox(height: QhSpacing.xs),
                    FilledButton(
                      onPressed: _applyDraft,
                      child: const Text('应用草稿'),
                    ),
                  ],
                ],
              ),
            ),
          if (_feedback.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: QhSpacing.sm),
              child: Text(
                _feedback,
                key: const ValueKey('appearance-feedback'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: _feedbackError ? palette.highRed : palette.mutedStrong,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AppearanceDraft {
  const _AppearanceDraft({
    required this.themeMode,
    required this.palette,
    required this.textSize,
    required this.dynamicColor,
  });

  final ThemeMode themeMode;
  final QhPaletteName palette;
  final QhTextSize textSize;
  final bool dynamicColor;
}

class MainTabsSettingsPage extends ConsumerWidget {
  const MainTabsSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    final controller = ref.read(appPreferencesProvider.notifier);
    final palette = QhPalette.of(context);
    final hidden = MainTab.values
        .where((tab) => !preferences.mainTabs.contains(tab))
        .toList(growable: false);
    final tabs = preferences.mainTabs;

    void move(int index, int delta) {
      final target = index + delta;
      if (target < 0 || target >= tabs.length) return;
      final next = List<MainTab>.of(tabs);
      final item = next.removeAt(index);
      next.insert(target, item);
      controller.setMainTabs(next);
    }

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('底栏页面'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.sm,
          QhSpacing.md,
          QhSpacing.xxl,
        ),
        children: [
          QhSettingsSurface(
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.md,
              vertical: QhSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: palette.canvas,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Symbols.settings_suggest_rounded,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: QhSpacing.sm),
                    Text('底栏页面', style: Theme.of(context).textTheme.titleSmall),
                  ],
                ),
                const SizedBox(height: QhSpacing.xs),
                for (var index = 0; index < tabs.length; index++)
                  _MainTabRow(
                    tab: tabs[index],
                    index: index,
                    count: tabs.length,
                    onMoveUp: () => move(index, -1),
                    onMoveDown: () => move(index, 1),
                    onRemove: tabs.length > 1
                        ? () => controller.setMainTabs(
                            tabs.where((item) => item != tabs[index]).toList(),
                          )
                        : null,
                  ),
                if (hidden.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
                    child: Divider(height: 1, color: palette.line),
                  ),
                  Text(
                    '可添加页面',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: palette.mutedStrong,
                    ),
                  ),
                  for (final tab in hidden)
                    Semantics(
                      button: true,
                      label: '添加${tab.title}',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(QhRadii.md),
                        onTap: () => controller.setMainTabs([...tabs, tab]),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: QhSpacing.xs,
                            vertical: QhSpacing.sm,
                          ),
                          child: Row(
                            children: [
                              Icon(Symbols.add_rounded, color: palette.primary),
                              const SizedBox(width: 10),
                              Expanded(child: Text(tab.title)),
                              Text(
                                '添加',
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: palette.primary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MainTabRow extends StatelessWidget {
  const _MainTabRow({
    required this.tab,
    required this.index,
    required this.count,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final MainTab tab;
  final int index;
  final int count;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: QhSpacing.xxs),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.canvas,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${index + 1}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: palette.mutedStrong,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              tab.title,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          IconButton(
            tooltip: '上移${tab.title}',
            onPressed: index > 0 ? onMoveUp : null,
            icon: const Icon(Symbols.arrow_upward_rounded),
          ),
          IconButton(
            tooltip: '下移${tab.title}',
            onPressed: index < count - 1 ? onMoveDown : null,
            icon: const Icon(Symbols.arrow_downward_rounded),
          ),
          IconButton(
            tooltip: '隐藏${tab.title}',
            onPressed: onRemove,
            icon: const Icon(Symbols.remove_rounded),
          ),
        ],
      ),
    );
  }
}

class CalendarDisplaySettingsPage extends ConsumerWidget {
  const CalendarDisplaySettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    final controller = ref.read(appPreferencesProvider.notifier);
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('月视图显示'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.sm,
          QhSpacing.md,
          QhSpacing.xxl,
        ),
        children: [
          QhSettingsSurface(
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.md,
              vertical: QhSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  key: const ValueKey('calendar-show-lunar'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('农历与节气'),
                  subtitle: const Text('在日期下显示农历日期和二十四节气'),
                  value: preferences.showLunar,
                  onChanged: controller.setShowLunar,
                ),
                SwitchListTile(
                  key: const ValueKey('calendar-show-holidays'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('节假日'),
                  subtitle: const Text('用节日名称替代农历，法定假期显示「休」，调休上班显示「班」'),
                  value: preferences.showHolidays,
                  onChanged: controller.setShowHolidays,
                ),
                SwitchListTile(
                  key: const ValueKey('calendar-show-observances'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('纪念日'),
                  subtitle: const Text('显示记者节、国家公祭日等纪念日'),
                  value: preferences.showObservances,
                  onChanged: preferences.showHolidays
                      ? controller.setShowObservances
                      : null,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: palette.line),
                ),
                Text('每天最多任务', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: QhSpacing.xs),
                QhSettingsChoiceGrid<int>(
                  values: QhPreferenceOptions.calendarTaskLimits,
                  selected: preferences.calendarMaxTasksPerDay,
                  labelOf: (value) => '$value 项',
                  maxColumns: 4,
                  onSelected: controller.setCalendarMaxTasksPerDay,
                ),
                const SizedBox(height: QhSpacing.md),
                Text('标题最多字数', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: QhSpacing.xs),
                QhSettingsChoiceGrid<int>(
                  values: QhPreferenceOptions.calendarTitleChars,
                  selected: preferences.calendarTitleChars,
                  labelOf: (value) => '$value 字',
                  maxColumns: 3,
                  onSelected: controller.setCalendarTitleChars,
                ),
                const SizedBox(height: QhSpacing.sm),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CompletedOptionsPage extends ConsumerWidget {
  const CompletedOptionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    final controller = ref.read(appPreferencesProvider.notifier);
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('已完成任务'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.sm,
          QhSpacing.md,
          QhSpacing.xxl,
        ),
        children: [
          QhSettingsSurface(
            padding: const EdgeInsets.symmetric(
              horizontal: QhSpacing.md,
              vertical: QhSpacing.xs,
            ),
            child: Column(
              children: [
                for (final mode in CompletedDisplayMode.values)
                  InkWell(
                    borderRadius: BorderRadius.circular(QhRadii.md),
                    onTap: () => controller.setCompletedMode(mode),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: QhSpacing.xxs,
                        vertical: QhSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            preferences.completedMode == mode
                                ? Symbols.radio_button_checked_rounded
                                : Symbols.radio_button_unchecked_rounded,
                            color: preferences.completedMode == mode
                                ? palette.primary
                                : palette.mutedStrong,
                          ),
                          const SizedBox(width: QhSpacing.xs),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  mode.label,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  mode.description,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: palette.mutedStrong),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: QhSpacing.xs),
                  child: Divider(height: 1, color: palette.line),
                ),
                QhSettingsActionRow(
                  icon: Symbols.task_alt_rounded,
                  title: '查看已完成任务',
                  onTap: () => context.push('/completed'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class TrashOptionsPage extends ConsumerWidget {
  const TrashOptionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    final controller = ref.read(appPreferencesProvider.notifier);
    final palette = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: () => Navigator.of(context).pop()),
        title: const Text('最近删除'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          QhSpacing.md,
          QhSpacing.sm,
          QhSpacing.md,
          QhSpacing.xxl,
        ),
        children: [
          QhSettingsSurface(
            padding: const EdgeInsets.all(QhSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('保留时间', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: QhSpacing.xs),
                QhSettingsChoiceGrid<int>(
                  values: QhPreferenceOptions.trashRetentionDays,
                  selected: preferences.trashRetentionDays,
                  labelOf: QhPreferenceOptions.trashRetentionLabel,
                  maxColumns: 2,
                  onSelected: controller.setTrashRetentionDays,
                ),
                const SizedBox(height: QhSpacing.sm),
                Text(
                  '超过保留时间后，任务会从最近删除中移除。',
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
