// Stable navigation IDs are shared by local preferences and portable archives.
// The More action is a projection only. Never persist a visible index.
// Every destination declares its gesture exclusions and initial placement.

enum BottomMode { more, scroll }

enum DrawerRange { full, edge, disabled }

enum NavigationGuard { tasks, matrix, calendar, settings, assistant, habits }

enum ReopenPolicy { restore, fresh }

/// A null default position keeps optional destinations out of new installations.
enum MainTab {
  tasks('任务', DrawerRange.full, NavigationGuard.tasks, 0, ReopenPolicy.restore),
  matrix(
    '矩阵',
    DrawerRange.full,
    NavigationGuard.matrix,
    1,
    ReopenPolicy.restore,
  ),
  calendar(
    '日历',
    DrawerRange.edge,
    NavigationGuard.calendar,
    2,
    ReopenPolicy.restore,
  ),
  mine(
    '我的',
    DrawerRange.full,
    NavigationGuard.settings,
    3,
    ReopenPolicy.restore,
  ),
  assistant(
    '助手',
    DrawerRange.full,
    NavigationGuard.assistant,
    4,
    ReopenPolicy.restore,
  ),
  habits(
    '习惯',
    DrawerRange.full,
    NavigationGuard.habits,
    null,
    ReopenPolicy.restore,
  );

  const MainTab(
    this.title,
    this.range,
    this.guard,
    this.initialPosition,
    this.reopen,
  );
  final String title;
  final DrawerRange range;
  final NavigationGuard guard;
  final int? initialPosition;
  final ReopenPolicy reopen;
  static final defaults = List<MainTab>.unmodifiable(
    values.where((t) => t.initialPosition != null).toList()
      ..sort((a, b) => a.initialPosition!.compareTo(b.initialPosition!)),
  );
  DrawerRange policy({
    required bool blocked,
    required bool board,
    required bool calendarBlocked,
  }) {
    if (blocked) return DrawerRange.disabled;
    return switch (guard) {
      NavigationGuard.tasks => board ? DrawerRange.edge : range,
      NavigationGuard.calendar =>
        calendarBlocked ? DrawerRange.disabled : range,
      NavigationGuard.matrix ||
      NavigationGuard.settings ||
      NavigationGuard.habits ||
      NavigationGuard.assistant => range,
    };
  }
}

/// Immutable enabled order, independent of the number of visible destinations.
class NavigationLayout {
  NavigationLayout(List<MainTab> tabs, this.mode)
    : tabs = List.unmodifiable(tabs) {
    if (tabs.isEmpty || tabs.toSet().length != tabs.length) {
      throw const FormatException('底栏页面无效');
    }
  }
  static const tabsKey = 'shell.main_tabs';
  static const modeKey = 'shell.main_tabs_mode';
  static const limit = 4;
  final List<MainTab> tabs;
  final BottomMode mode;

  /// Habit preferences v1 accepts -1 through 5. Never clamp a newer index.
  static bool canMirrorPosition(int index) => index >= -1 && index <= 5;
  static ({List<T> direct, List<T> extra}) partition<T>(
    List<T> order,
    BottomMode mode,
  ) {
    final fold = mode == BottomMode.more && order.length > limit;
    return (
      direct: fold ? order.sublist(0, limit) : order,
      extra: fold ? order.sublist(limit) : <T>[],
    );
  }

  late final _slots = partition(tabs, mode);
  bool get folded => extra.isNotEmpty;
  List<MainTab> get direct => _slots.direct;
  List<MainTab> get extra => _slots.extra;
  MainTab resolve(MainTab requested, {MainTab? origin}) {
    if (tabs.contains(requested)) return requested;
    if (origin != null && tabs.contains(origin)) return origin;
    return tabs.contains(MainTab.tasks) ? MainTab.tasks : tabs.first;
  }

  int index(MainTab tab) {
    final i = tabs.indexOf(resolve(tab));
    return folded && i >= limit ? limit : i;
  }

  NavigationLayout withPosition(int pos) {
    final other = tabs.where((t) => t != MainTab.habits).toList();
    if (pos >= 0) other.insert(pos.clamp(0, other.length), MainTab.habits);
    return NavigationLayout(other.isEmpty ? [MainTab.tasks] : other, mode);
  }

  Map<String, dynamic> toJson() => {
    tabsKey: tabs.map((t) => t.name).toList(),
    modeKey: mode.name,
  };
  factory NavigationLayout.parse(Object? raw) {
    if (raw is! Map || raw.length != 2 || raw[tabsKey] is! List) {
      throw const FormatException('导航偏好格式不兼容');
    }
    final ids = raw[tabsKey] as List;
    final mode = BottomMode.values
        .where((m) => m.name == raw[modeKey])
        .firstOrNull;
    final list = ids
        .map((id) => MainTab.values.where((t) => t.name == id).firstOrNull)
        .whereType<MainTab>()
        .toList();
    if (mode == null || list.length != ids.length) {
      throw const FormatException('请升级清辉清单以读取导航偏好');
    }
    return NavigationLayout(list, mode);
  }
}
