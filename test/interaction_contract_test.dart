import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/app/app_preferences.dart';
import 'package:qinghui_tasks/domain/services/generated/qh_interaction_rules.dart';
import 'package:qinghui_tasks/domain/services/interaction_rules.dart';

void main() {
  final cases =
      jsonDecode(
            File('design/parity/interaction-cases.json').readAsStringSync(),
          )
          as Map<String, dynamic>;

  test('loads the shared interaction rule version', () {
    expect(QhInteractionRulesData.rules['version'], 1);
  });

  test('production preference constants stay aligned with shared rules', () {
    expect(
      QhPreferenceOptions.trashRetentionDays,
      QhInteractionRules.trashRetentionDays,
    );
    expect(
      QhPreferenceOptions.trashRetentionDefault,
      QhInteractionRules.trashRetentionDefaultDays,
    );
    expect(
      QhPreferenceOptions.calendarTaskLimits,
      QhInteractionRules.calendarTaskLimits,
    );
    expect(
      QhPreferenceOptions.calendarTitleChars,
      QhInteractionRules.calendarTitleChars,
    );
    for (final days in QhPreferenceOptions.trashRetentionDays) {
      expect(
        QhPreferenceOptions.trashRetentionLabel(days),
        QhInteractionRules.trashRetentionLabel(days),
      );
    }
    for (final mode in CompletedDisplayMode.values) {
      expect(
        mode.label,
        QhInteractionRules.settingsCompletedModeTitle(mode.name),
        reason: '${mode.name} label',
      );
      expect(
        mode.description,
        QhInteractionRules.settingsCompletedModeDescription(mode.name),
        reason: '${mode.name} description',
      );
    }
  });

  test('all shared interaction cases match the Flutter rules', () {
    var total = 0;
    for (final entry in cases.entries) {
      final group = entry.key;
      for (final raw in entry.value as List) {
        total++;
        final vector = raw as List;
        final name = vector[0] as String;
        final inputs = vector[1] as List;
        final expected = vector[2];
        final actual = _evaluate(group, inputs);
        if (expected is num && actual is num) {
          expect(
            actual.toDouble(),
            closeTo(expected.toDouble(), 0.0001),
            reason: '$group: $name',
          );
        } else {
          expect(actual, expected, reason: '$group: $name');
        }
      }
    }
    expect(total, 142);
  });
}

Object? _evaluate(String group, List<dynamic> args) {
  String s(int index) => args[index] as String;
  int i(int index) => (args[index] as num).toInt();
  double d(int index) => (args[index] as num).toDouble();
  bool b(int index) => args[index] as bool;

  switch (group) {
    case 'agentAwaitsApproval':
      return QhInteractionRules.agentAwaitsApproval(s(0), b(1), b(2));
    case 'agentFollowLatest':
      return QhInteractionRules.agentFollowLatest(b(0), b(1), d(2));
    case 'scheduleEndAfterStart':
      return QhInteractionRules.scheduleEndAfterStart(s(0), s(1), s(2));
    case 'scheduleRangeAllowed':
      return QhInteractionRules.scheduleRangeAllowed(
        s(0),
        s(1),
        s(2),
        s(3),
        b(4),
      );
    case 'scheduleToolLabel':
      return QhInteractionRules.scheduleToolLabel(
        s(0),
        s(1),
        s(2),
        s(3),
        b(4),
        s(5),
        s(6),
      );
    case 'expandedMonthDate':
      return QhInteractionRules.expandedMonthDate(s(0), s(1), s(2), b(3));
    case 'monthExpansionAnchor':
      return QhInteractionRules.monthExpansionAnchor(s(0), s(1), s(2));
    case 'calendarMonthTaskLimit':
      return QhInteractionRules.calendarMonthTaskLimit(i(0));
    case 'calendarMonthCellSlotCount':
      return QhInteractionRules.calendarMonthCellSlotCount(i(0), i(1));
    case 'calendarMonthTitleChars':
      return QhInteractionRules.calendarMonthTitleChars(i(0));
    case 'calendarMonthVisibleTaskCount':
      return QhInteractionRules.calendarMonthVisibleTaskCount(i(0), i(1));
    case 'calendarMonthOverflowCount':
      return QhInteractionRules.calendarMonthOverflowCount(i(0), i(1));
    case 'calendarMonthShowsTaskBars':
      return QhInteractionRules.calendarMonthShowsTaskBars(b(0));
    case 'calendarMonthCellSlotHeight':
      return QhInteractionRules.calendarMonthCellSlotHeight(d(0), i(1), d(2));
    case 'calendarMonthTitleFontSize':
      return QhInteractionRules.calendarMonthTitleFontSize(
        d(0),
        d(1),
        i(2),
        d(3),
        d(4),
      );
    case 'calendarMonthEntrySortKey':
      return QhInteractionRules.calendarMonthEntrySortKey(b(0), s(1), s(2));
    case 'completionTarget':
      final target = QhInteractionRules.completionTarget(s(0), s(1), s(2));
      return [target.id, target.occurrenceDate];
    case 'taskDetailScrimAlpha':
      return QhInteractionRules.taskDetailScrimAlpha(d(0), d(1));
    case 'scrimAlpha':
      return QhInteractionRules.scrimAlpha(s(0));
    case 'scrimTintsStatusBar':
      return QhInteractionRules.scrimTintsStatusBar(s(0));
    case 'scrimTintsNavigationBar':
      return QhInteractionRules.scrimTintsNavigationBar(s(0));
    case 'taskDetailCompactCap':
      return QhInteractionRules.taskDetailCompactCap(d(0), d(1), b(2));
    case 'settingsCompletedModeTitle':
      return QhInteractionRules.settingsCompletedModeTitle(s(0));
    case 'settingsCompletedModeDescription':
      return QhInteractionRules.settingsCompletedModeDescription(s(0));
    case 'settingsShortcutGridColumns':
      return QhInteractionRules.settingsShortcutGridColumns(i(0));
    case 'settingsHomeLabel':
      return QhInteractionRules.settingsHomeLabel(s(0));
    case 'trashRetentionLabel':
      return QhInteractionRules.trashRetentionLabel(i(0));
    case 'trashRestoreSuccess':
      return QhInteractionRules.trashRestoreSuccess(s(0), s(1));
    case 'settingsHomeSectionTitle':
      return QhInteractionRules.settingsHomeSectionTitle(s(0));
    case 'accountIdentityChanges':
      return QhInteractionRules.accountIdentityChanges(s(0), s(1), s(2), s(3));
    case 'accountSyncRequiresRiskConfirmation':
      return QhInteractionRules.accountSyncRequiresRiskConfirmation(
        b(0),
        i(1),
        b(2),
      );
    case 'accountOfflineWarning':
      return QhInteractionRules.accountOfflineWarning(s(0));
    case 'accountOfflineMessage':
      return QhInteractionRules.accountOfflineMessage(s(0), s(1));
    case 'completedInCurrentWeek':
      return QhInteractionRules.completedInCurrentWeek(i(0), i(1));
    default:
      throw StateError('Unmapped interaction case group: $group');
  }
}
