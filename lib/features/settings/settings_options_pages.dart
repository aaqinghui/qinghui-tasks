// Setting option pages for appearance, bottom tabs, calendar display, completed
// tasks, trash retention and external calendar subscriptions.
// Values persist through AppPreferences; platform capabilities clamp drafts.
import 'package:qinghui_tasks/design/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../habits/habit_page.dart';
import '../../application/habit_controller.dart';
import '../../app/app_preferences.dart';
import '../../application/navigation_controller.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_components.dart';
import '../../design/qh_theme.dart';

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

    final more = preferences.bottomMode == BottomMode.more;
    void saveTabs(List<MainTab> next, {BottomMode? mode}) {
      try {
        final desired = NavigationLayout(next, mode ?? preferences.bottomMode);
        controller.saveNavigation(desired, expected: preferences.navigation);
        if (!MediaQuery.disableAnimationsOf(context) &&
            ModalRoute.isCurrentOf(context) == true) {
          HapticFeedback.lightImpact();
        }
        if (next.indexOf(MainTab.habits) != tabs.indexOf(MainTab.habits)) {
          ref.read(habitRevisionProvider.notifier).refresh();
        }
      } on Object {
        controller.refreshNavigation();
        showQhMessage(
          ScaffoldMessenger.of(context),
          '底栏设置保存失败',
          actionLabel: '重试',
          onAction: () {
            if (context.mounted && ModalRoute.isCurrentOf(context) == true) {
              saveTabs(next, mode: mode);
            }
          },
        );
      }
    }

    void move(int index, int delta) {
      final target = index + delta;
      if (target < 0 || target >= tabs.length) return;
      final next = List<MainTab>.of(tabs);
      final item = next.removeAt(index);
      next.insert(target, item);
      saveTabs(next);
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
          Padding(
            padding: const EdgeInsets.fromLTRB(
              QhSpacing.xs,
              QhSpacing.xs,
              QhSpacing.xs,
              QhSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('底栏显示', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: QhSpacing.xs),
                LayoutBuilder(
                  builder: (context, box) => QhSegmented(
                    labels: const ['更多模式', '横向滑动'],
                    width: box.maxWidth,
                    selectedIndex: more ? 0 : 1,
                    onSelect: (i) {
                      if (i != (more ? 0 : 1)) {
                        saveTabs(
                          tabs,
                          mode: i == 0 ? BottomMode.more : BottomMode.scroll,
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          // Card consumes the appearance `card` radius from CardTheme;
          // antiAlias clips ripples and per-row semantics stay separate.
          Card(
            clipBehavior: Clip.antiAlias,
            semanticContainer: false,
            child: Padding(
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
                      Text(
                        more ? '常用页面' : '底栏页面',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: QhSpacing.xs),
                  for (var index = 0; index < tabs.length; index++) ...[
                    if (more && index == NavigationLayout.limit)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: QhSpacing.sm,
                        ),
                        child: Text(
                          '更多',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    _MainTabRow(
                      key: ValueKey(tabs[index]),
                      tab: tabs[index],
                      index: index,
                      count: tabs.length,
                      onMoveUp: () => move(index, -1),
                      onMoveDown: () => move(index, 1),
                      onRemove: tabs.length > 1
                          ? () => saveTabs(
                              tabs
                                  .where((item) => item != tabs[index])
                                  .toList(),
                            )
                          : null,
                    ),
                  ],
                  if (hidden.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: QhSpacing.xs,
                      ),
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
                          onTap: () => saveTabs([...tabs, tab]),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: QhSpacing.xs,
                              vertical: QhSpacing.sm,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Symbols.add_rounded,
                                  color: palette.primary,
                                ),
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
          ),
        ],
      ),
    );
  }
}

class _MainTabRow extends StatelessWidget {
  const _MainTabRow({
    super.key,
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
          Card(
            clipBehavior: Clip.antiAlias,
            semanticContainer: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: QhSpacing.md,
                vertical: QhSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HabitVisibilitySwitch(calendar: true),
                  QhSwitchTile(
                    key: const ValueKey('calendar-show-lunar'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('农历与节气'),
                    subtitle: const Text('在日期下显示农历日期和二十四节气'),
                    value: preferences.showLunar,
                    onChanged: controller.setShowLunar,
                  ),
                  QhSwitchTile(
                    key: const ValueKey('calendar-show-holidays'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('节假日'),
                    subtitle: const Text('用节日名称替代农历，法定假期显示「休」，调休上班显示「班」'),
                    value: preferences.showHolidays,
                    onChanged: controller.setShowHolidays,
                  ),
                  QhSwitchTile(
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
          Card(
            clipBehavior: Clip.antiAlias,
            semanticContainer: false,
            child: Padding(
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
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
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
          Card(
            clipBehavior: Clip.antiAlias,
            semanticContainer: false,
            child: Padding(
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
          ),
        ],
      ),
    );
  }
}
