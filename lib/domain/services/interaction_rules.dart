// Port of shared schedule, scrim, calendar-month and settings interaction rules.
// The generated data file mirrors design/parity/interaction-rules.json and
// all 142 shared cases are exercised by interaction_contract_test.dart.
import 'dart:math' as math;

import 'generated/qh_interaction_rules.dart';

/// Pure interaction decisions shared with the Android/HarmonyOS reference.
/// Generated data keeps thresholds and copy aligned with the parity contract.
/// Shared pure interaction decisions verified by the 142 parity cases.
abstract final class QhInteractionRules {
  static Map<String, Object?> get _rules => QhInteractionRulesData.rules;

  static Map<String, Object?> _map(String key) {
    final value = _rules[key];
    return value is Map
        ? Map<String, Object?>.from(value)
        : const <String, Object?>{};
  }

  static double _number(Object? value) => (value as num).toDouble();
  static int _int(Object? value) => (value as num).toInt();

  static final Map<String, Object?> _motion = QhInteractionRulesData.motion;
  static final Map<String, Object?> _opacity = QhInteractionRulesData.opacity;
  static final Map<String, Object?> _control = QhInteractionRulesData.control;

  static double get taskDetailScrim => _number(_opacity['taskDetailScrim']);
  static double get scrimOverlay => _number(_opacity['overlay']);
  static double get agentScrollFollowThresholdDp =>
      _number(_map('agentScroll')['followThresholdDp']);
  static double get pullRefreshResistance =>
      _number(_map('pullRefresh')['resistance']);
  static double get pullRefreshIndicatorHeight =>
      _number(_map('pullRefresh')['indicatorHeight']);
  static double get pullRefreshTriggerDistance =>
      _number(_map('pullRefresh')['triggerDistance']);
  static double get pullRefreshMaxDistance =>
      _number(_map('pullRefresh')['maxDistance']);
  static double get spinnerDiameter => _number(_map('spinner')['diameter']);
  static double get spinnerStrokeWidth =>
      _number(_map('spinner')['strokeWidth']);
  static int get settingsShortcutColumns =>
      _int(_control['settingsShortcutColumns']);
  static List<int> get calendarTaskLimits {
    final month = _map('calendarMonth');
    return [
      for (
        var value = _int(month['taskLimitMin']);
        value <= _int(month['taskLimitMax']);
        value++
      )
        value,
    ];
  }

  static List<int> get calendarTitleChars =>
      (_map('calendarMonth')['titleChars'] as List? ?? const [])
          .map(_int)
          .toList(growable: false);
  static List<int> get trashRetentionDays =>
      (_map('trashLifecycle')['retentionOptions'] as List? ?? const [])
          .whereType<Map>()
          .map((option) => _int(option['days']))
          .toList(growable: false);
  static int get trashRetentionDefaultDays =>
      _int(_map('trashLifecycle')['defaultRetentionDays']);
  static int get sheetMillis => _int(_motion['sheetMs']);
  static int get standardMillis => _int(_motion['standardMs']);
  static int get emphasizedMillis => _int(_motion['emphasizedMs']);
  static int get scrimMillis => _int(_motion['scrimMs']);
  static int get completionFeedbackMillis =>
      _int(_map('feedback')['completionMillis']);
  static int get completionHoldMillis =>
      _int(_map('feedback')['completionHoldMillis']);
  static String get completionBusyLabel =>
      _map('feedback')['completionBusyLabel'] as String;

  static bool agentAwaitsApproval(String status, bool write, bool matched) {
    return write &&
        matched &&
        const {
          'pending',
          'waiting',
          'running',
          'sleeping',
          'unknown',
        }.contains(status);
  }

  static bool agentFollowLatest(
    bool following,
    bool userScrollFinished,
    double distanceToEndDp,
  ) {
    return userScrollFinished
        ? distanceToEndDp <= agentScrollFollowThresholdDp
        : following;
  }

  static double taskDetailScrimAlpha(double reveal, double expansion) {
    return taskDetailScrim * reveal * (1 - expansion);
  }

  static double taskDetailCompactCap(
    double windowHeight,
    double statusTop,
    bool canExpand,
  ) {
    final taskDetail = _map('taskDetail');
    final cap = _number(
      canExpand ? taskDetail['readingCap'] : taskDetail['draftCap'],
    );
    return math.min(windowHeight * cap, math.max(0, windowHeight - statusTop));
  }

  static double scrimAlpha(String surface) {
    return surface == 'taskDetail' ? taskDetailScrim : scrimOverlay;
  }

  static bool scrimTintsStatusBar(String surface) {
    return _scrimSurface(surface)?['statusBar'] != false;
  }

  static bool scrimTintsNavigationBar(String surface) {
    return _scrimSurface(surface)?['navigationBar'] != false;
  }

  static Map<String, Object?>? _scrimSurface(String surface) {
    final scrim = _map('scrim');
    final surfaces = scrim['surfaces'];
    if (surfaces is! Map) return null;
    final value = surfaces[surface];
    return value is Map ? Map<String, Object?>.from(value) : null;
  }

  static String settingsCompletedModeTitle(String mode) {
    return _completedMode(mode)['title'] as String? ?? '';
  }

  static String settingsCompletedModeDescription(String mode) {
    return _completedMode(mode)['description'] as String? ?? '';
  }

  static Map<String, Object?> _completedMode(String mode) {
    final modes = _map('settings')['completedModes'];
    if (modes is Map) {
      final value = modes[mode] ?? modes['collapse'];
      if (value is Map) return Map<String, Object?>.from(value);
    }
    return const {};
  }

  static int settingsShortcutGridColumns(int itemCount) {
    return math.min(settingsShortcutColumns, itemCount).clamp(1, 1000);
  }

  static int calendarMonthTaskLimit(int value) {
    final month = _map('calendarMonth');
    final minimum = _int(month['taskLimitMin']);
    final maximum = _int(month['taskLimitMax']);
    return value.clamp(minimum, maximum);
  }

  static int calendarMonthTitleChars(int value) {
    final chars = _map('calendarMonth')['titleChars'] as List? ?? const [];
    final ints = chars.map(_int).toList();
    return ints.contains(value) ? value : ints.last;
  }

  static int calendarMonthCellSlotCount(int total, int maximum) {
    return total <= 0 ? 0 : calendarMonthTaskLimit(maximum);
  }

  static int calendarMonthVisibleTaskCount(int total, int maximum) {
    return math.min(math.max(total, 0), calendarMonthTaskLimit(maximum));
  }

  static int calendarMonthOverflowCount(int total, int maximum) {
    return math.max(0, total - calendarMonthVisibleTaskCount(total, maximum));
  }

  static bool calendarMonthShowsTaskBars(bool expanded) => !expanded;

  static double calendarMonthCellSlotHeight(
    double availableHeight,
    int slotCount,
    double gap,
  ) {
    if (availableHeight <= 0 || slotCount <= 0) return 0;
    final safeGap = math.max(0, gap);
    return math.max(
      1,
      (availableHeight - safeGap * (slotCount - 1)) / slotCount,
    );
  }

  static double calendarMonthTitleFontSize(
    double preferredFont,
    double textWidth,
    int maxChars,
    double slotHeight,
    double minFont,
  ) {
    final month = _map('calendarMonth');
    final horizontal = math.max(1, textWidth) / math.max(1, maxChars);
    final vertical =
        math.max(1, slotHeight - _number(month['titleVerticalInset'])) /
        _number(month['titleLineFactor']);
    return math.max(
      minFont,
      math.min(preferredFont, math.min(horizontal, vertical)),
    );
  }

  static String calendarMonthEntrySortKey(
    bool completed,
    String time,
    String title,
  ) {
    return '${completed ? '1' : '0'}|${time.trim().isEmpty ? '00:00' : time}|$title';
  }

  static String settingsHomeSectionTitle(String group) {
    final home = _map('settings')['home'];
    if (home is Map) {
      return home[group == 'display' ? 'preferencesTitle' : 'dataTitle']
              as String? ??
          '';
    }
    return '';
  }

  static String settingsHomeLabel(String route) {
    final home = _map('settings')['home'];
    if (home is Map) {
      final pages = home['pages'];
      if (pages is Map) return pages[route] as String? ?? route;
    }
    return route;
  }

  static String trashRetentionLabel(int days) {
    final retention = _map('trashLifecycle');
    final options = retention['retentionOptions'];
    if (options is List) {
      final matching = options.whereType<Map>().where(
        (option) => _int(option['days']) == days,
      );
      if (matching.isNotEmpty) return matching.first['label'] as String;
      final fallback = options.whereType<Map>().where(
        (option) =>
            _int(option['days']) == _int(retention['defaultRetentionDays']),
      );
      if (fallback.isNotEmpty) return fallback.first['label'] as String;
    }
    return '';
  }

  static String trashRestoreSuccess(String title, String project) {
    final template =
        _map('trashLifecycle')['restoreSuccessTemplate'] as String? ?? '';
    return template.replaceAllMapped(
      RegExp(r'\{(title|project)\}'),
      (match) => match.group(1) == 'title' ? title : project,
    );
  }

  static bool completedInCurrentWeek(int timestampMillis, int weekStartMillis) {
    return timestampMillis >= weekStartMillis;
  }

  static String scheduleEndAfterStart(
    String previousStart,
    String previousEnd,
    String nextStart,
  ) {
    final moveSameDay = _map('schedule')['moveSameDayEndWithStart'] == true;
    return (moveSameDay && previousStart == previousEnd) ||
            previousEnd.compareTo(nextStart) < 0
        ? nextStart
        : previousEnd;
  }

  static bool scheduleRangeAllowed(
    String startDate,
    String startTime,
    String endDate,
    String endTime,
    bool allDay,
  ) {
    return endDate.compareTo(startDate) >= 0 &&
        (allDay ||
            (startTime.isNotEmpty &&
                endTime.isNotEmpty &&
                (endDate.compareTo(startDate) > 0 ||
                    endTime.compareTo(startTime) > 0)));
  }

  static String scheduleToolLabel(
    String startDate,
    String startTime,
    String endDate,
    String endTime,
    bool allDay,
    String today,
    String tomorrow,
  ) {
    if (startDate.isEmpty) return startTime;
    final start = startDate == today
        ? '今天'
        : startDate == tomorrow
        ? '明天'
        : _monthDay(startDate);
    final dateLabel = endDate.isNotEmpty && endDate != startDate
        ? '$start–${_monthDay(endDate)}'
        : start;
    if (allDay) return '$dateLabel, 全天';
    if (startTime.isEmpty) return dateLabel;
    if (endTime.isNotEmpty) return '$dateLabel, $startTime-$endTime';
    return '$dateLabel, $startTime';
  }

  static String _monthDay(String date) {
    final month = int.parse(date.substring(5, 7));
    final day = int.parse(date.substring(8, 10));
    return '$month月$day日';
  }

  static String expandedMonthDate(
    String visibleMonth,
    String currentExpandedDate,
    String nextDate,
    bool schedule,
  ) {
    final expandAdjacent = _map('month')['expandAdjacentDate'] == true;
    return schedule &&
            nextDate != currentExpandedDate &&
            (expandAdjacent ||
                (nextDate.length >= 7 &&
                    nextDate.substring(0, 7) == visibleMonth))
        ? nextDate
        : '';
  }

  static String monthExpansionAnchor(
    String currentAnchor,
    String currentExpandedDate,
    String nextExpandedDate,
  ) {
    final keepAnchor = _map('month')['keepExpansionAnchor'] == true;
    return nextExpandedDate.isEmpty ||
            (keepAnchor &&
                currentExpandedDate.isNotEmpty &&
                currentAnchor.isNotEmpty)
        ? currentAnchor
        : nextExpandedDate;
  }

  static bool accountIdentityChanges(
    String previousEmail,
    String previousServer,
    String nextEmail,
    String nextServer,
  ) {
    final previous = previousEmail.trim();
    if (previous.isEmpty) return false;
    String normalizeServer(String value) {
      var normalized = value.trim();
      while (normalized.endsWith('/')) {
        normalized = normalized.substring(0, normalized.length - 1);
      }
      return normalized;
    }

    return previous.toLowerCase() != nextEmail.trim().toLowerCase() ||
        normalizeServer(previousServer) != normalizeServer(nextServer);
  }

  static bool accountSyncRequiresRiskConfirmation(
    bool syncFailed,
    int conflicts,
    bool hasUnsyncedData,
  ) {
    return syncFailed || conflicts > 0 || hasUnsyncedData;
  }

  static String accountOfflineWarning(String action) {
    final sync = _map('accountSync');
    return (sync['offlineWarningTemplate'] as String? ?? '').replaceAll(
      '{action}',
      action,
    );
  }

  static String accountOfflineMessage(String action, String detail) {
    final sync = _map('accountSync');
    final fallback = sync['offlineDefaultDetail'] as String? ?? '';
    final normalized = detail.trim().isEmpty ? fallback : detail;
    return (sync['offlineMessageTemplate'] as String? ?? '')
        .replaceAll('{detail}', normalized)
        .replaceAll('{action}', action);
  }

  static ({String id, String occurrenceDate}) completionTarget(
    String taskId,
    String seriesId,
    String originalDate,
  ) {
    if (seriesId.isNotEmpty && originalDate.isNotEmpty) {
      return (id: seriesId, occurrenceDate: originalDate);
    }
    return (id: taskId, occurrenceDate: '');
  }
}
