import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../app/app_preferences.dart';
import '../../application/task_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';

class SettingsHomePage extends ConsumerWidget {
  const SettingsHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final preferences = ref.watch(appPreferencesProvider);
    final preferencesController = ref.read(appPreferencesProvider.notifier);
    final trashCount = ref.watch(
      taskControllerProvider.select((state) => state.trash.length),
    );
    final palette = QhPalette.of(context);
    return Column(
      children: [
        const QhPageHeader(title: '我的'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 112),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
                child: Material(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(QhRadii.lg),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(QhRadii.lg),
                    onTap: () => context.push('/sync'),
                    child: Padding(
                      padding: const EdgeInsets.all(QhSpacing.md),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: palette.primarySoft,
                              borderRadius: BorderRadius.circular(QhRadii.md),
                            ),
                            child: Icon(
                              Symbols.cloud_off_rounded,
                              color: palette.primary,
                            ),
                          ),
                          const SizedBox(width: QhSpacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '本地模式',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '无需账号，任务保存在这台设备',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: palette.mutedStrong),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Symbols.chevron_right_rounded,
                            color: palette.muted,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const _SectionTitle('外观'),
              _SettingsGroup(
                children: [
                  _ChoiceRow<ThemeMode>(
                    icon: Symbols.contrast_rounded,
                    label: '主题',
                    values: ThemeMode.values,
                    selected: preferences.themeMode,
                    labelOf: (value) => switch (value) {
                      ThemeMode.system => '跟随系统',
                      ThemeMode.light => '浅色',
                      ThemeMode.dark => '深色',
                    },
                    onSelected: preferencesController.setThemeMode,
                  ),
                  _ChoiceRow<QhTextSize>(
                    icon: Symbols.format_size_rounded,
                    label: '应用字号',
                    values: QhTextSize.values,
                    selected: preferences.textSize,
                    labelOf: (value) => value.label,
                    onSelected: preferencesController.setTextSize,
                  ),
                  _ChoiceRow<CompletedDisplayMode>(
                    icon: Symbols.check_circle_rounded,
                    label: '已完成任务',
                    values: CompletedDisplayMode.values,
                    selected: preferences.completedMode,
                    labelOf: (value) => value.label,
                    onSelected: preferencesController.setCompletedMode,
                  ),
                ],
              ),
              const _SectionTitle('月视图显示'),
              _SettingsGroup(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Symbols.calendar_month_rounded),
                    title: const Text('农历与节气'),
                    value: preferences.showLunar,
                    onChanged: preferencesController.setShowLunar,
                  ),
                  SwitchListTile(
                    secondary: const Icon(Symbols.celebration_rounded),
                    title: const Text('节假日'),
                    value: preferences.showHolidays,
                    onChanged: preferencesController.setShowHolidays,
                  ),
                  SwitchListTile(
                    secondary: const Icon(Symbols.event_rounded),
                    title: const Text('纪念日'),
                    subtitle: const Text('需先开启节假日'),
                    value: preferences.showObservances,
                    onChanged: preferences.showHolidays
                        ? preferencesController.setShowObservances
                        : null,
                  ),
                ],
              ),
              const _SectionTitle('品牌配色'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
                child: Wrap(
                  spacing: QhSpacing.xs,
                  runSpacing: QhSpacing.xs,
                  children: [
                    for (final paletteName in QhPaletteName.values)
                      _PaletteChip(
                        name: paletteName,
                        selected: preferences.palette == paletteName,
                        onTap: () =>
                            preferencesController.setPalette(paletteName),
                      ),
                  ],
                ),
              ),
              const _SectionTitle('数据'),
              _SettingsGroup(
                children: [
                  ListTile(
                    leading: const Icon(Symbols.folder_rounded),
                    title: const Text('清单管理'),
                    subtitle: const Text('改名、改色、归档与恢复'),
                    trailing: const Icon(Symbols.chevron_right_rounded),
                    onTap: () => context.push('/projects'),
                  ),
                  ListTile(
                    leading: const Icon(Symbols.folder_copy_rounded),
                    title: const Text('清单模板'),
                    subtitle: const Text('保存并复用清单结构与相对日期'),
                    trailing: const Icon(Symbols.chevron_right_rounded),
                    onTap: () => context.push('/templates'),
                  ),
                  ListTile(
                    leading: const Icon(Symbols.backup_rounded),
                    title: const Text('个人备份'),
                    subtitle: const Text('导出或导入本机 JSON 文件'),
                    trailing: const Icon(Symbols.chevron_right_rounded),
                    onTap: () => context.push('/backup'),
                  ),
                  ListTile(
                    leading: const Icon(Symbols.delete_rounded),
                    title: const Text('最近删除'),
                    subtitle: Text(
                      trashCount == 0 ? '没有待恢复的任务' : '$trashCount 项可恢复',
                    ),
                    trailing: const Icon(Symbols.chevron_right_rounded),
                    onTap: () => context.push('/trash'),
                  ),
                  ListTile(
                    leading: const Icon(Symbols.info_rounded),
                    title: const Text('关于清辉清单'),
                    subtitle: const Text('Flutter 0.1.0 · 本地优先'),
                    onTap: () => showAboutDialog(
                      context: context,
                      applicationName: '清辉清单',
                      applicationVersion: '0.1.0',
                      children: const [
                        Text('把任务、日期、提醒和日历放在同一处，离线也能使用。'),
                        SizedBox(height: QhSpacing.xs),
                        Text('当前版本使用独立应用身份和本地数据库，不读取旧原生应用的数据。'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.lg,
        QhSpacing.lg,
        QhSpacing.lg,
        QhSpacing.xs,
      ),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: QhPalette.of(context).mutedStrong,
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: QhSpacing.md),
      child: Material(
        color: palette.surface,
        borderRadius: BorderRadius.circular(QhRadii.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var index = 0; index < children.length; index++) ...[
              if (index > 0)
                Divider(height: 1, indent: 56, color: palette.line),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}

class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.icon,
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
  });

  final IconData icon;
  final String label;
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        QhSpacing.md,
        QhSpacing.sm,
        QhSpacing.md,
        QhSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 21, color: QhPalette.of(context).mutedStrong),
              const SizedBox(width: QhSpacing.sm),
              Text(label, style: Theme.of(context).textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: QhSpacing.xs),
          Wrap(
            spacing: QhSpacing.xs,
            runSpacing: QhSpacing.xs,
            children: [
              for (final value in values)
                ChoiceChip(
                  label: Text(labelOf(value)),
                  selected: value == selected,
                  onSelected: (_) => onSelected(value),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaletteChip extends StatelessWidget {
  const _PaletteChip({
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final QhPaletteName name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (name) {
      QhPaletteName.qinghui => QhColors.qinghuiPrimary,
      QhPaletteName.ocean => QhColors.oceanPrimary,
      QhPaletteName.amber => QhColors.amberPrimary,
      QhPaletteName.rose => QhColors.rosePrimary,
    };
    final label = switch (name) {
      QhPaletteName.qinghui => '清辉蓝',
      QhPaletteName.ocean => '湖青',
      QhPaletteName.amber => '琥珀',
      QhPaletteName.rose => '绯红',
    };
    return ChoiceChip(
      avatar: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}
