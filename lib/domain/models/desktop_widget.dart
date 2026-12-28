// Stable names form the Android/ArkTS host contract. Configuration stays on
// this device and is never merged with the user's task data or preferences.
// Unknown schema versions must not be rewritten as a default configuration.

/// Desktop types shared by the gallery, projection and platform registrations.
enum DeskKind {
  today('今日待办', '今天与逾期的待办'),
  list('指定清单', '清单、标签或筛选器'),
  fiveDays('近日安排', '今天起的五天'),
  quickAdd('快速添加', '一键记录待办'),
  nextTask('下一件事', '最近的定时安排'),
  monthAgenda('月历日程', '本月和今天的安排'),
  dayProgress('今日进度', '今日完成数与进度'),
  assistant('助手快捷入口', '打开助手输入框');

  const DeskKind(this.label, this.description);
  final String label;
  final String description;
  bool get isList => this == today || this == list;
  bool get hasAdd => isList || this == fiveDays;
  bool get large => this == fiveDays || this == monthAgenda;
  bool get staticContent => this == assistant || this == quickAdd;
  List<String> sizes(bool harmony) => large
      ? const ['4×4']
      : isList
      ? (harmony ? const ['2×2', '4×4'] : const ['4×2', '4×4'])
      : this == dayProgress && !harmony
      ? const ['2×2', '4×2']
      : const ['2×2'];
}

/// Immutable device-only settings. Changing presentation never changes scope.
class DesktopConfig {
  DesktopConfig(this.kind, [Map<String, dynamic> values = const {}])
    : values = Map.unmodifiable(values);
  final DeskKind kind;
  final Map<String, dynamic> values;
  static const presets = ['清辉默认', '极简', '紧凑', '半透明', '深色'];
  static const _appearance = [
    'theme',
    'accent',
    'opacity',
    'font',
    'density',
    'time',
    'project',
    'priority',
    'header',
  ];

  /// Drop aliases and all task references on workspace and source revocation.
  DesktopConfig get appearanceOnly => DesktopConfig(kind, {
    for (final key in _appearance)
      if (values.containsKey(key)) key: values[key],
    if (private) 'private': true,
  });

  String text(String key, [String fallback = '']) =>
      values[key] as String? ?? fallback;
  bool flag(String key, [bool fallback = false]) =>
      values[key] as bool? ?? fallback;
  String get source => text(
    'source',
    kind == DeskKind.nextTask
        ? 'all'
        : kind == DeskKind.list
        ? ''
        : 'project',
  );
  String get projectId => text('projectId', 'inbox');
  String get sourceId => text('sourceId');
  String get alias => text('alias');
  bool get private => kind.isList && flag('private');
  bool get showAdd => kind.hasAdd && flag('add', true) && !private;
  bool get compact => text('density') == 'compact';
  int get opacity =>
      ((values['opacity'] as num?)?.round() ?? 100).clamp(0, 100);
  String get theme => text('theme', 'auto');
  String get font => text('font', 'normal');
  String get accent => text('accent', 'auto');
  String get suggestedSize => text('size');
  DesktopConfig withValues(Map<String, dynamic> changes) => DesktopConfig(
    kind,
    {...values, ...changes}..removeWhere((_, v) => v == null),
  );
  DesktopConfig style(String preset) {
    final copy = Map<String, dynamic>.of(values)
      ..removeWhere((k, _) => _appearance.contains(k));
    if (preset == '极简') copy['time'] = false;
    if (preset == '紧凑') copy['density'] = 'compact';
    if (preset == '半透明') copy['opacity'] = 80;
    if (preset == '深色') copy['theme'] = 'dark';
    return DesktopConfig(kind, copy);
  }

  List<String> get styles => [
    presets.first,
    if (kind.hasAdd) ...presets.sublist(1, 3),
    ...presets.sublist(3),
  ];
  String get preset {
    for (final name in styles) {
      final c = style(name);
      if (c.compact == compact &&
          c.theme == theme &&
          c.opacity == opacity &&
          c.accent == accent &&
          c.font == font &&
          c.flag('time', true) == flag('time', true) &&
          !flag('priority') &&
          !flag('project') &&
          flag('header', true)) {
        return name;
      }
    }
    return '自定义';
  }

  Map<String, Object> toJson() => {
    'schema': 1,
    'kind': kind.name,
    'options': values,
  };
  factory DesktopConfig.decode(Map<String, dynamic> json) {
    if (json['schema'] != 1) throw const FormatException('组件设置版本不可用');
    return DesktopConfig(
      DeskKind.values.byName(json['kind'] as String),
      Map<String, dynamic>.from(json['options'] as Map),
    );
  }
}

/// The host provides logical bounds, not a promise that a certain grid size
/// always fits the same number of rows. All three renderers use this budget.
class DesktopLayout {
  const DesktopLayout(
    this.rows,
    this.overflow,
    this.rowHeight,
    this.weekHeight,
    this.weekLimit,
    this.cellHeight,
    this.monthRows,
    this.calendarFont,
  );
  final int rows,
      overflow,
      rowHeight,
      weekHeight,
      weekLimit,
      cellHeight,
      monthRows,
      calendarFont;
  Map<String, int> toJson() => {
    'limit': rows,
    'more': overflow,
    'rowHeight': rowHeight,
    'weekHeight': weekHeight,
    'weekLimit': weekLimit,
    'cellHeight': cellHeight,
    'calendarFont': calendarFont,
  };
  factory DesktopLayout.measure(
    DesktopConfig c,
    Map<String, dynamic> window, {
    required String size,
    num height = 0,
    num width = 0,
    double scale = 1,
  }) {
    final large = size == '4×4' || c.kind.large;
    final h =
        (height > 0
                ? height
                : large
                ? 315
                : size == '2×2'
                ? 152
                : 125)
            .floor();
    final w = width > 0
        ? width
        : size == '2×2'
        ? 150
        : 285;
    final font = switch (c.font) {
      'small' => 12,
      'large' => 17,
      _ => 14,
    };
    final count = (window['count'] as int?) ?? 0;
    final row = (font * scale * 1.55).floor().clamp(c.compact ? 28 : 34, 56);
    final header = c.showAdd || c.flag('header', true);
    var available = h - 20 - (header ? row : 0);
    final weekHeight = (14 * scale * 1.7).ceil().clamp(c.compact ? 28 : 40, 56);
    var weekLimit = 0, cell = 0, weeks = 0, calendarFont = 12;
    if (c.kind == DeskKind.fiveDays) {
      available -= (40 * scale).ceil();
      if (w >= 210 && available >= weekHeight + 20) {
        weekLimit = ((available - 20) ~/ weekHeight).clamp(1, 4);
        available = 0;
      }
    } else if (c.kind == DeskKind.monthAgenda) {
      final days = window['days'] as List? ?? const [];
      weeks = days.isEmpty
          ? 6
          : ((days.first['week'] as int) - 1 + days.length + 6) ~/ 7;
      // Keep the month grid and every date action, dropping detail rows first.
      cell = (available ~/ (weeks + 1)).clamp(10, 25);
      calendarFont = ((cell - 3) / 1.35).floor().clamp(
        6,
        (12 * scale).ceil().clamp(10, 18),
      );
      available -= cell * (weeks + 1);
    }
    final reserve = count * row > available ? 22 : 0;
    final limit = ((available - reserve) ~/ row).clamp(0, 32);
    final rows = c.kind == DeskKind.nextTask ? 1 : limit;
    return DesktopLayout(
      rows,
      (count - rows).clamp(0, count),
      row,
      weekHeight,
      weekLimit,
      cell,
      weeks,
      calendarFont,
    );
  }
}
