#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
main="$root/app/src/main/java/com/qinghui/tasks/MainActivity.kt"
max_lines=2000

if [[ ! -f "$main" ]]; then
  echo "missing MainActivity.kt" >&2
  exit 1
fi

lines="$(wc -l < "$main" | tr -d ' ')"
if (( lines > max_lines )); then
  echo "MainActivity.kt is $lines lines; maximum is $max_lines" >&2
  exit 1
fi

required_files=(
  "app/src/main/java/com/qinghui/tasks/commands/TaskCommandCoordinator.kt"
  "app/src/main/java/com/qinghui/tasks/commands/TaskCommandPlanner.kt"
  "app/src/main/java/com/qinghui/tasks/MainShellState.kt"
  "app/src/main/java/com/qinghui/tasks/SettingsNavigationState.kt"
  "app/src/main/java/com/qinghui/tasks/SettingsShellHost.kt"
  "app/src/main/java/com/qinghui/tasks/QinghuiLaunchEffects.kt"
  "app/src/main/java/com/qinghui/tasks/QinghuiReminderAccess.kt"
  "app/src/main/java/com/qinghui/tasks/QinghuiSyncLifecycle.kt"
  "app/src/main/java/com/qinghui/tasks/QinghuiDrawerSheet.kt"
  "app/src/main/java/com/qinghui/tasks/QinghuiShellDialogs.kt"
  "app/src/main/java/com/qinghui/tasks/ExternalCalendarController.kt"
  "app/src/main/java/com/qinghui/tasks/ExternalCalendarPageHost.kt"
  "app/src/main/java/com/qinghui/tasks/PageTransition.kt"
  "app/src/main/java/com/qinghui/tasks/TaskRepeatAndReminder.kt"
  "app/src/main/java/com/qinghui/tasks/sync/SyncController.kt"
  "app/src/main/java/com/qinghui/tasks/sync/SyncPresentation.kt"
  "app/src/main/java/com/qinghui/tasks/design/QhBackupMergeDialog.kt"
  "app/src/test/java/com/qinghui/tasks/commands/TaskCommandPlannerTest.kt"
  "app/src/test/java/com/qinghui/tasks/MainShellStateTest.kt"
  "app/src/test/java/com/qinghui/tasks/SettingsNavigationStateTest.kt"
  "app/src/test/java/com/qinghui/tasks/TaskRepeatAndReminderTest.kt"
  "app/src/test/java/com/qinghui/tasks/sync/SyncPresentationTest.kt"
)

for relative in "${required_files[@]}"; do
  if [[ ! -s "$root/$relative" ]]; then
    echo "missing or empty refactor boundary: $relative" >&2
    exit 1
  fi
done

forbidden=(
  "fun reminderTimeLabels("
  "fun repeatRuleLabel("
  "private val taskTabs"
  "private enum class MainSection"
  "S3SyncClient("
  "HttpSyncClient("
  "SyncCoordinator.withLock"
  "TaskBackup.encode("
  "TaskBackup.decode("
  "CreateDocument("
  "OpenDocument("
  "QhSyncSettings("
  "QhSyncServerSettings("
  "QhS3Settings("
  "QhSyncConflictDialog("
  "QhBackupMergeDialog("
  "ExternalCalendarScreen("
  "ExternalCalendarSyncClient("
  "ExternalCalendarStore("
  "rememberLauncherForActivityResult"
  "BroadcastReceiver"
  "SyncEvent."
  "TaskQuickActionsSheet("
  "TaskSortDialog("
  "RepeatEditChoiceDialog("
  "QhDrawer("
)

for pattern in "${forbidden[@]}"; do
  if grep -Fq "$pattern" "$main"; then
    echo "MainActivity.kt still owns: $pattern" >&2
    exit 1
  fi
done

command_count="$(grep -Fc "taskCommands." "$main" || true)"
if (( command_count < 5 )); then
  echo "MainActivity.kt does not route task actions through TaskCommandCoordinator" >&2
  exit 1
fi

echo "MainActivity structure OK: $lines/$max_lines lines"
