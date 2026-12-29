// Isolated, non-persistent controls for checking the production components.
import 'package:material_symbols_icons/symbols.dart';
import 'package:qinghui_tasks/design/generated/qh_tokens.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_appearance.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/domain/models/appearance.dart';

/// Local changes are discarded when the preview closes.
class CardGallery extends StatefulWidget {
  const CardGallery({super.key});
  @override
  State<CardGallery> createState() => _CardGalleryState();
}

class _CardGalleryState extends State<CardGallery> {
  bool open = true, inset = false, long = false;
  int count = 9, index = 0;
  QhArrivalSignal? arrival;
  static const samples = [
    ('今天', Symbols.today_rounded, '今天没有安排', ''),
    ('收集箱', Symbols.inbox_rounded, '收集箱是空的', ''),
    ('搜索', Symbols.search_off_rounded, '没有匹配结果', ''),
    ('已完成', Symbols.task_alt_rounded, '待办都完成了', '可在已完成任务中查看'),
    ('清单', Symbols.folder_open_rounded, '还没有自定义清单', '点右上角新建清单，用清单把不同方向的任务分开。'),
  ];

  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final (_, icon, title, message) = samples[index];
    return Scaffold(
      appBar: AppBar(title: const Text('分组与空状态')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(QhSpacing.md),
          children: [
            QhAppearanceScope(
              config: AppearanceConfig(preset: inset ? 'compact' : 'calm'),
              child: QhSectionCard(
                margin: EdgeInsets.zero,
                showDividers: false,
                children: [
                  QhGroupHeading(
                    title: '示例分组',
                    count: count,
                    dotColor: palette.primary,
                    animateCount: true,
                    expanded: open,
                    onToggle: () => setState(() => open = !open),
                  ),
                  QhGroupReveal(
                    expanded: open,
                    child: QhSettingsActionGroup(
                      children: [
                        QhSettingsActionRow(
                          icon: Symbols.layers_rounded,
                          title: '分隔线',
                          value: inset ? '缩进浅细线' : '用间距分组',
                          onTap: () => setState(() => inset = !inset),
                        ),
                        QhSettingsActionRow(
                          icon: Symbols.category_rounded,
                          title: '分类名称',
                          trailing: QhCategoryBadge(
                            label: long ? '需要核对的跨组项目材料' : '学习',
                            icon: '📚',
                            color: palette.amber,
                          ),
                          onTap: () => setState(() => long = !long),
                        ),
                        QhSettingsActionRow(
                          icon: Symbols.add_rounded,
                          title: '改变数量',
                          value: '$count',
                          onTap: () => setState(
                            () => count = count == 11 ? 9 : count + 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: QhSpacing.md),
            Card(
              clipBehavior: Clip.antiAlias,
              child: QhArrival(
                signal: arrival,
                paintKey: const ValueKey('gallery-arrival'),
                radius: QhRadii.section,
                color: palette.green,
                child: QhLocalPress(
                  key: const ValueKey('gallery-local-press'),
                  highlightColor: palette.primarySoft,
                  onTap: () => setState(() => arrival = QhArrivalSignal()),
                  builder: (pressure) => Padding(
                    padding: const EdgeInsets.all(QhSpacing.md),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '按压与落位',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        AnimatedBuilder(
                          animation: pressure,
                          child: Icon(
                            Symbols.task_alt_rounded,
                            color: palette.primary,
                          ),
                          builder: (_, icon) => Transform.scale(
                            scale:
                                1 -
                                (1 - QhControl.settingPressScale) *
                                    pressure.value,
                            transformHitTests: false,
                            child: icon,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: QhSpacing.md),
            QhChoiceField<int>(
              label: '空状态',
              value: index,
              choices: {for (final (i, s) in samples.indexed) i: s.$1},
              onChanged: (value) => setState(() => index = value),
            ),
            QhEmptyState(
              icon: icon,
              title: title,
              message: message,
              action: index == 4
                  ? FilledButton.icon(
                      onPressed: () => showQhMessage(
                        ScaffoldMessenger.of(context),
                        '此示例不保存清单',
                      ),
                      icon: const Icon(Symbols.add_rounded),
                      label: const Text('新建清单'),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
