// Standalone interaction fixture, never connected to a user database.
// Run with flutter run -t tool/habit_preview.dart --dart-define=COUNT=30.
// The production list shares the same row and progress controls.
import 'package:qinghui_tasks/design/material.dart';
import 'package:qinghui_tasks/design/qh_components.dart';
import 'package:qinghui_tasks/design/qh_theme.dart';
import 'package:qinghui_tasks/features/habits/habit_tiles.dart';

void main() => runApp(
  MaterialApp(
    theme: QhTheme.light(),
    home: const HabitPreview(
      count: int.fromEnvironment('COUNT', defaultValue: 10),
    ),
  ),
);

class HabitPreview extends StatefulWidget {
  const HabitPreview({super.key, required this.count});
  final int count;
  @override
  State<HabitPreview> createState() => _PreviewState();
}

class _PreviewState extends State<HabitPreview> {
  bool today = false, collapsed = false;
  late final names = [
    for (int i = 0; i < widget.count; i++)
      i < 5 ? ['早起', '阅读', '喝水', '跑步', '饮水'][i] : '习惯 ${i + 1}',
  ];
  final values = {1: 20, 2: 3, 3: 2, 4: 750};
  final removed = <int>{};
  int target(int i) => switch (i) {
    1 => 30,
    2 => 8,
    3 => 3,
    4 => 1500,
    _ => 1,
  };
  int amount(int i) => values[i] ?? 0;
  bool done(int i) => amount(i) >= target(i);
  int? step(int i) => switch (i) {
    1 => 10,
    2 => 1,
    4 => 250,
    _ => null,
  };
  void record(int i) {
    if (step(i) == null && done(i)) return;
    final n = step(i) ?? 1;
    setState(() => values[i] = amount(i) + n);
    if (i != 4) return;
    final messenger = ScaffoldMessenger.of(context)..removeCurrentSnackBar();
    showQhMessage(
      messenger,
      '饮水 +$n 毫升',
      actionLabel: '撤销',
      onAction: () {
        if (mounted) setState(() => values[i] = amount(i) - n);
      },
    );
  }

  void page(String title, Widget child) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: child,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final ids = [
      for (var i = 0; i < names.length; i++)
        if (!removed.contains(i)) i,
    ];
    final daily = ids.where((i) => i != 3);
    final summary = HabitSummary(
      days: (daily.where(done).length, daily.length),
      weeks: (done(3) ? 1 : 0, ids.contains(3) ? 1 : 0),
    );
    void add() {
      var name = '';
      page(
        '新建习惯',
        Column(
          children: [
            TextField(onChanged: (s) => name = s),
            FilledButton(
              onPressed: () {
                if (name.trim().isEmpty) return;
                setState(() {
                  values[names.length] = 0;
                  names.add(name);
                });
                Navigator.pop(context);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(today ? '今天' : '习惯'),
        actions: [
          IconButton(
            tooltip: '统计',
            onPressed: () => page('统计', summary),
            icon: const Icon(Icons.bar_chart),
          ),
          IconButton(
            tooltip: '新增',
            onPressed: add,
            icon: const Icon(Icons.add),
          ),
          IconButton(
            tooltip: '管理习惯',
            onPressed: () => page(
              '管理',
              ListView(
                children: [
                  for (final i in removed)
                    ListTile(
                      title: Text(names[i]),
                      trailing: TextButton(
                        onPressed: () {
                          setState(() => removed.remove(i));
                          Navigator.pop(context);
                        },
                        child: const Text('恢复'),
                      ),
                    ),
                ],
              ),
            ),
            icon: const Icon(Icons.tune),
          ),
        ],
      ),
      body: ListView(
        children: [
          if (today) const ListTile(title: Text('整理会议记录')),
          if (today)
            ListTile(
              title: const Text('今日习惯'),
              onTap: () => setState(() => collapsed = !collapsed),
            ),
          if (!today || !collapsed) ...[
            summary,
            if (ids.isEmpty)
              Center(
                child: FilledButton(onPressed: add, child: const Text('新建习惯')),
              ),
            QhSectionCard(
              children: [
                for (final i in ids.take(today ? 3 : ids.length))
                  HabitRow(
                    key: ValueKey(i),
                    name: names[i],
                    icon: switch (i) {
                      1 => Icons.book,
                      2 || 4 => Icons.water_drop_outlined,
                      3 => Icons.directions_run,
                      _ => Icons.sunny,
                    },
                    progress: step(i) == null
                        ? '${amount(i)}/${target(i)}'
                        : done(i)
                        ? '已达标'
                        : '',
                    meter: step(i) == null
                        ? null
                        : (
                            value: amount(i),
                            goal: target(i),
                            unit: i == 1
                                ? '分钟'
                                : i == 2
                                ? '杯'
                                : '毫升',
                          ),
                    done: done(i),
                    step: step(i),
                    onOpen: () => page(
                      names[i],
                      ListTile(
                        title: const Text('删除'),
                        onTap: () {
                          setState(() => removed.add(i));
                          Navigator.pop(context);
                        },
                      ),
                    ),
                    onRecord: () => record(i),
                  ),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: today ? 1 : 0,
        onDestinationSelected: (i) => setState(() => today = i == 1),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.check), label: '习惯'),
          NavigationDestination(icon: Icon(Icons.today), label: '今天'),
        ],
      ),
    );
  }
}
