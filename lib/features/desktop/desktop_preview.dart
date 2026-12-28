// A read-only preview of the same sanitized payload that goes to the host.
// Gallery cards only use synthetic rows. Never put private data into semantics
// or attach working task handlers to a mock of a desktop widget.
import 'package:qinghui_tasks/design/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../design/generated/qh_tokens.dart';
import '../../data/desktop_store.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/desktop_widget.dart';
import '../../domain/services/local_date.dart';

IconData deskIcon(DeskKind kind) => switch (kind) {
  DeskKind.today => Symbols.task_alt_rounded,
  DeskKind.list => Symbols.list_rounded,
  DeskKind.fiveDays => Symbols.view_week_rounded,
  DeskKind.quickAdd => Symbols.add_rounded,
  DeskKind.nextTask => Symbols.schedule_rounded,
  DeskKind.monthAgenda => Symbols.calendar_month_rounded,
  DeskKind.dayProgress => Symbols.donut_large_rounded,
  DeskKind.assistant => Symbols.auto_awesome_rounded,
};

Map<String, dynamic> deskExample(DeskKind k, {DateTime? today}) {
  final now = today ?? DateTime.now();
  String column(int i) {
    final date = addCalendarDays(now, i);
    return date.month == now.month
        ? '${date.day}'
        : '${date.month}/${date.day}';
  }

  final month = k == DeskKind.monthAgenda;
  return {
    'title': month ? '${now.month}月' : k.label,
    'count': 3,
    'total': 3,
    'done': 2,
    'target': '收集箱',
    'rows': [
      for (final (i, name) in ['整理读书笔记', '准备周会提纲', '去公园散步'].indexed)
        {'title': name, 'detail': '${10 + i * 3}:30'},
    ],
    'days': [
      for (
        var i = 0;
        i < (month ? DateTime(now.year, now.month + 1, 0).day : 5);
        i++
      )
        {
          'week':
              (month
                      ? DateTime(now.year, now.month, i + 1)
                      : addCalendarDays(now, i))
                  .weekday,
          'day': month ? i + 1 : addCalendarDays(now, i).day,
          if (!month) 'label': column(i),
          'count': i % 3,
          'items': [
            for (final name in ['整理资料', '慢跑'].take(i % 3))
              {'title': name, 'detail': name == '慢跑' ? '10:30' : '全天'},
          ],
        },
    ],
  };
}

class DesktopPreview extends StatelessWidget {
  const DesktopPreview({
    super.key,
    required this.config,
    required this.window,
    required this.size,
    this.night = false,
    this.mini = false,
    this.host,
  });
  final DesktopConfig config;
  final Map<String, dynamic> window;
  final String size;
  final bool night, mini;
  final DeskHost? host;
  @override
  Widget build(BuildContext context) {
    final palette = QhPalette.of(context);
    final dark = config.theme == 'dark' || config.theme == 'auto' && night;
    final base = dark ? QhColors.darkSurface : QhColors.lightSurface;
    final ink = dark ? QhColors.darkInk : QhColors.lightInk;
    final accent =
        QhPaletteName.values
            .where((p) => p.name == config.accent)
            .firstOrNull
            ?.color ??
        palette.primary;
    final color = dark
        ? Color.lerp(accent, QhColors.lightSurface, .48)!
        : accent;
    final scale = switch (config.font) {
      'large' => 1.2,
      'small' => .87,
      _ => 1.0,
    };
    final font = Theme.of(context).textTheme.bodyMedium!.copyWith(
      color: ink,
      fontSize: QhSpacing.md * scale,
    );
    final type = config.kind;
    final data = window;
    final days = (data['days'] as List?) ?? [];
    final rows = (data['rows'] as List?) ?? [];
    final square = size == '2×2';
    final only = config.private || data['private'] == true;
    final count = data['total'] as int? ?? 0;
    final done = data['done'] as int? ?? 0;
    final layout = DesktopLayout.measure(
      config,
      data,
      size: size,
      width: host?.width ?? 0,
      height: host?.height ?? 0,
      scale: host?.scale ?? MediaQuery.textScalerOf(context).scale(1),
    );
    final narrow = type == DeskKind.fiveDays
        ? layout.weekLimit == 0
        : MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final shown = rows.take(mini ? layout.rows.clamp(0, 2) : layout.rows);
    final title = only ? type.label : data['title'] as String? ?? type.label;
    Widget line(
      String s, {
      bool strong = false,
      Color? tint,
      double ratio = 1,
    }) => Text(
      s,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: font.copyWith(
        color: tint,
        fontWeight: strong ? FontWeight.w700 : FontWeight.normal,
        fontSize: font.fontSize! * ratio,
      ),
    );
    final parts = <Widget>[
      if (data['invalid'] == true || data['unbound'] == true)
        line(data['invalid'] == true ? '来源不可用' : '点此设置', strong: true)
      else if (type.staticContent) ...[
        CircleAvatar(
          backgroundColor: color,
          foregroundColor: base,
          child: Icon(deskIcon(type)),
        ),
        const SizedBox(height: QhSpacing.xs),
        line(type.label, strong: true),
        if (data['target'] != null) line(data['target'], ratio: .8),
      ] else if (type == DeskKind.dayProgress) ...[
        SizedBox.square(
          dimension: QhControl.minTouch,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: count + done == 0 ? 0 : done / (count + done),
                color: color,
                backgroundColor: color.withValues(alpha: .16),
              ),
              line(
                done + count == 0 ? '—' : '$done/${count + done}',
                strong: true,
                ratio: .8,
              ),
            ],
          ),
        ),
        const SizedBox(height: QhSpacing.xs),
        line(count + done == 0 ? '暂无安排' : '今日进度', strong: true),
      ] else ...[
        if (type != DeskKind.nextTask &&
            (config.flag('header', true) || only || config.showAdd))
          Row(
            children: [
              Expanded(
                child: line(
                  only || config.flag('header', true) ? title : '',
                  strong: true,
                  tint: color,
                ),
              ),
              if (!only && type.isList && config.flag('header', true))
                line('$count ', tint: color, ratio: .8),
              if (config.showAdd)
                Icon(Symbols.add_circle_rounded, color: color),
            ],
          ),
        if (only) ...[
          line('$count 项', strong: true, tint: color, ratio: 1.7),
          line(isoDate(DateTime.now()), ratio: .8),
        ] else ...[
          if (type == DeskKind.fiveDays)
            Row(
              children: [
                for (final day in days)
                  Expanded(
                    child: Column(
                      children: [
                        line(day['label'] ?? '${day["day"]}', strong: true),
                        line('${day["count"]}项', tint: color, ratio: .74),
                        if (!narrow)
                          for (final entry
                              in ((day['items'] as List?) ?? const []).take(
                                layout.weekLimit,
                              )) ...[
                            const SizedBox(height: QhSpacing.xs),
                            line(entry['title'], ratio: .76),
                            if (config.flag('time', true))
                              if (config.flag('time', true))
                                line(entry['detail'], ratio: .64, tint: color),
                          ],
                        if (!narrow && day['count'] > layout.weekLimit)
                          line(
                            '+${day["count"] - layout.weekLimit}',
                            ratio: .75,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          if (type == DeskKind.monthAgenda && days.isNotEmpty)
            Table(
              children: [
                for (
                  var week = 0;
                  week < ((days.first['week'] as int) - 1 + days.length) / 7;
                  week++
                )
                  TableRow(
                    children: [
                      for (var wd = 0; wd < 7; wd++)
                        Builder(
                          builder: (_) {
                            final i =
                                week * 7 + wd - (days.first['week'] as int) + 1;
                            if (i < 0 || i >= days.length) {
                              return const SizedBox.shrink();
                            }
                            final marked = days[i]['count'] > 0;
                            return Center(
                              child: line(
                                '${days[i]["day"]}',
                                tint: marked ? color : ink,
                                strong: marked,
                                ratio: .72,
                              ),
                            );
                          },
                        ),
                    ],
                  ),
              ],
            ),
          if (type == DeskKind.nextTask && rows.isNotEmpty)
            line(rows.first['detail'], strong: true, tint: color, ratio: 1.25),
          if (type != DeskKind.fiveDays || narrow)
            for (final r in shown)
              Padding(
                padding: EdgeInsets.symmetric(
                  vertical: config.compact ? QhSpacing.xxs / 2 : QhSpacing.xxs,
                ),
                child: Row(
                  children: [
                    if (type != DeskKind.nextTask) ...[
                      Icon(
                        r['complete'] == true
                            ? Symbols.check_circle_rounded
                            : Symbols.circle_rounded,
                        size: QhSpacing.sm,
                        color: color,
                      ),
                      const SizedBox(width: QhSpacing.xs),
                    ],
                    Expanded(
                      child: line(
                        r['title'],
                        strong: type == DeskKind.nextTask,
                      ),
                    ),
                    if (!mini &&
                        !narrow &&
                        type != DeskKind.nextTask &&
                        !square &&
                        r['detail'] != '')
                      Flexible(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: line(r['detail'], tint: color, ratio: .76),
                        ),
                      ),
                  ],
                ),
              ),
          if (rows.isEmpty && type != DeskKind.fiveDays)
            line(type == DeskKind.nextTask ? '近期没有定时安排' : '暂无待办', ratio: .88),
          if ((data['count'] ?? 0) > shown.length &&
              type != DeskKind.nextTask &&
              type != DeskKind.fiveDays)
            line(
              '还有 ${data["count"] - shown.length} 项',
              ratio: .77,
              tint: color,
            ),
        ],
      ],
    ];
    final contents = Container(
      padding: const EdgeInsets.all(QhSpacing.sm),
      decoration: BoxDecoration(
        color: base.withValues(alpha: config.opacity / 100),
        borderRadius: BorderRadius.circular(QhRadii.section),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: config.opacity < 75 ? base.withValues(alpha: .8) : null,
          borderRadius: BorderRadius.circular(QhRadii.sm),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: parts,
        ),
      ),
    );
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: night
                ? [QhColors.darkLine, QhColors.qinghuiSoftDark]
                : [QhColors.oceanSoftLight, QhColors.qinghuiSoftLight],
          ),
          borderRadius: BorderRadius.circular(QhRadii.section),
        ),
        child: Padding(
          padding: EdgeInsets.all(mini ? QhSpacing.xs : QhSpacing.md),
          child: Center(
            child: mini
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: square
                          ? QhControl.menuWidth
                          : QhControl.menuMaxWidth,
                      child: contents,
                    ),
                  )
                : ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: square
                          ? QhControl.menuWidth
                          : QhControl.drawerWidth,
                    ),
                    child: contents,
                  ),
          ),
        ),
      ),
    );
  }
}
