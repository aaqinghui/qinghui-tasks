// The development gallery uses the production tool faces and Material themes.
// Only this screen simulates delayed completions. No sample writes app data.
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/tasks/quick_add_sheet.dart';
import 'package:qinghui_tasks/features/tasks/task_date_time_sheet.dart';
import 'package:qinghui_tasks/domain/models/task.dart';

/// Standalone button comparisons at the current gallery width and text scale.
class ButtonGallery extends StatefulWidget {
  const ButtonGallery({super.key});
  @override
  State<ButtonGallery> createState() => _ButtonGalleryState();
}

class _ButtonGalleryState extends State<ButtonGallery> {
  int mode = 0;
  bool slow = false;
  final chosen = <String, String>{};
  final failed = <String>{};
  static const _tools = [
    (Symbols.flag_rounded, '优先级', ['无优先级', '低优先级', '中优先级', '高优先级']),
    (Symbols.sell_rounded, '标签', ['本周', '重要', '待确认']),

    (Symbols.more_vert_rounded, '更多操作', ['分类 · 工作', '分类 · 生活', '详细设置']),
  ];

  TaskSchedule _schedule = const TaskSchedule();
  String? _list;
  List<TaskChecklistItem> _steps = const [];
  Future<void> _date() async {
    final next = await showTaskDateTimeSheet(
      context,
      _schedule,
      singleReminder: true,
    );
    if (mounted && next != null) setState(() => _schedule = next);
  }

  Future<void> _checklist() async {
    final next = await showQuickChecklistSheet(
      context,
      items: _steps,
      checkedAt: {},
    );
    if (mounted && next != null) setState(() => _steps = next);
  }

  Future<void> _choose() async {
    final next = await showChoiceSheet<String>(
      context,
      title: '清单',
      selected: _list ?? '收集箱',
      choices: {
        for (final name in [
          '收集箱',
          '工作',
          '生活',
          '旅行计划',
          '家庭采购',
          '产品设计',
          '读书笔记',
          '学习',
          '运动',
          '摄影',
        ])
          name: name,
      },
    );
    if (mounted && next != null) setState(() => _list = next);
  }

  Widget _sample(String name, {bool icon = false}) {
    final id = ValueKey('button-example-$name');
    final selectedMode = mode;
    return QhButtonAction(
      resetKey: mode,
      icon: icon,
      onPressed: mode == 2
          ? null
          : () async {
              final reject = selectedMode == 1 && failed.add(name);
              if (!reject) failed.remove(name);
              await Future<void>.delayed(
                Duration(milliseconds: slow ? 1200 : 480),
              );
              return !reject;
            },
      builder: (press, child, phase) {
        final style = qhResultStyle(context, phase);
        if (name == 'fab' || name == 'circle') {
          return QhButtonMotion(
            icon: true,
            enabled: press != null,
            child: FloatingActionButton(
              key: id,
              heroTag: null,
              tooltip: '添加',
              onPressed: press,
              backgroundColor: style?.backgroundColor?.resolve({}),
              foregroundColor: style?.foregroundColor?.resolve({}),
              shape: name == 'circle' ? const CircleBorder() : null,
              child: child,
            ),
          );
        }
        return switch (name) {
          'plain' => IconButton(
            key: id,
            onPressed: press,
            style: style,
            tooltip: '添加',
            icon: child,
          ),
          'tinted' => IconButton.filledTonal(
            key: id,
            onPressed: press,
            style: style,
            tooltip: '添加',
            icon: child,
          ),
          'icon' => IconButton.filled(
            key: id,
            onPressed: press,
            style: style,
            tooltip: '添加',
            icon: child,
          ),
          'filled' => FilledButton(
            key: id,
            onPressed: press,
            style: style,
            child: child,
          ),
          'tonal' => FilledButton.tonal(
            key: id,
            onPressed: press,
            style: style,
            child: child,
          ),
          'outlined' => OutlinedButton(
            key: id,
            onPressed: press,
            style: style,
            child: child,
          ),
          _ => TextButton(
            key: id,
            onPressed: press,
            style: style,
            child: child,
          ),
        };
      },
      child: icon ? const Icon(Symbols.add_rounded) : const Text('保存'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final date = taskScheduleLabel(
      _schedule.date,
      _schedule.dueTime,
      _schedule.endDate,
      _schedule.endTime,
      DateTime.now(),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('按钮')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: QhSpacing.sm),
          children: [
            const QhSettingsSectionTitle('工具图标'),
            QhToolStrip(
              children: [
                QhToolButton(
                  icon: Symbols.calendar_month_rounded,
                  semanticLabel: date.isEmpty ? '日期与时间' : '日程，$date',
                  active: date.isNotEmpty,
                  onTap: mode == 2 ? null : _date,
                ),
                for (final (icon, name, items) in _tools) ...[
                  if (icon == Symbols.more_vert_rounded) ...[
                    QhToolButton(
                      icon: Symbols.folder_open_rounded,
                      semanticLabel: _list == null ? '清单' : '清单，$_list',
                      active: _list != null && _list != '收集箱',
                      onTap: mode == 2 ? null : _choose,
                    ),
                    QhToolButton(
                      icon: Symbols.checklist_rounded,
                      semanticLabel: _steps.isEmpty
                          ? '待办'
                          : '待办，${_steps.length}项',
                      active: _steps.isNotEmpty,
                      onTap: mode == 2 ? null : _checklist,
                    ),
                  ],
                  QhMenuButton<String>(
                    enabled: mode != 2,
                    tooltip: name,
                    itemBuilder: (_) => [
                      for (final value in items)
                        PopupMenuItem(
                          value: value,
                          child: Row(
                            children: [
                              Expanded(child: Text(value)),
                              if (chosen[name] == value)
                                const Icon(Symbols.check_rounded),
                            ],
                          ),
                        ),
                    ],
                    onSelected: (v) => setState(() {
                      if (v == '无优先级' || chosen[name] == v && name == '标签') {
                        chosen.remove(name);
                      } else {
                        chosen[name] = v;
                      }
                    }),
                    child: QhToolIcon(
                      icon: icon,
                      enabled: mode != 2,
                      active: chosen.containsKey(name),
                      showMarker: name != '优先级',
                      color: switch (chosen[name]) {
                        '高优先级' => palette.highRed,
                        '中优先级' => palette.amber,
                        _ => null,
                      },
                    ),
                  ),
                ],
              ],
            ),
            const QhSettingsSectionTitle('图标按钮'),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final n in ['plain', 'tinted', 'icon', 'fab', 'circle'])
                  _sample(n, icon: true),
              ],
            ),
            const QhSettingsSectionTitle('操作按钮'),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              runSpacing: QhSpacing.xs,
              children: [
                for (final n in ['filled', 'tonal', 'outlined', 'text'])
                  _sample(n),
              ],
            ),
            const SizedBox(height: QhSpacing.lg),
            LayoutBuilder(
              builder: (_, box) => QhSegmented(
                width: box.maxWidth,
                labels: const ['正常', '模拟失败', '禁用'],
                selectedIndex: mode,
                onSelect: (i) => setState(() {
                  mode = i;
                  failed.clear();
                }),
              ),
            ),
            QhSwitchTile(
              title: const Text('模拟慢操作'),
              value: slow,
              onChanged: (v) => setState(() => slow = v),
            ),
          ],
        ),
      ),
    );
  }
}
