// Persistent navigation state for the main tabs, task locations and overlays.
// Search, drawer and calendar expansion are transient; the selected main tab
// and task list survive process restarts through shared preferences.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/app_preferences.dart';
import '../domain/models/organizer.dart';
import '../domain/models/task.dart';

enum MainTab {
  tasks('任务'),
  matrix('矩阵'),
  calendar('日历'),
  mine('我的'),
  assistant('助手');

  const MainTab(this.title);

  final String title;
}

enum TaskView { today, inbox, upcoming, all, project, category, filter }

class TaskLocation {
  const TaskLocation(
    this.view, {
    this.projectId,
    this.categoryId,
    this.filterId,
  });

  const TaskLocation.today() : this(TaskView.today);
  const TaskLocation.inbox() : this(TaskView.inbox);
  const TaskLocation.upcoming() : this(TaskView.upcoming);
  const TaskLocation.all() : this(TaskView.all);
  const TaskLocation.project(String id) : this(TaskView.project, projectId: id);
  const TaskLocation.category(String id)
    : this(TaskView.category, categoryId: id);
  const TaskLocation.filter(String id) : this(TaskView.filter, filterId: id);

  final TaskView view;
  final String? projectId;
  final String? categoryId;
  final String? filterId;

  @override
  bool operator ==(Object other) {
    return other is TaskLocation &&
        other.view == view &&
        other.projectId == projectId &&
        other.categoryId == categoryId &&
        other.filterId == filterId;
  }

  @override
  int get hashCode => Object.hash(view, projectId, categoryId, filterId);
}

class MainTabController extends Notifier<MainTab> {
  static const _storageKey = 'shell.main_tab';
  late SharedPreferences _preferences;

  @override
  MainTab build() {
    final preferences = ref.watch(sharedPreferencesProvider);
    _preferences = preferences;
    final saved = preferences.getString(_storageKey);
    return MainTab.values.firstWhere(
      (tab) => tab.name == saved,
      orElse: () => MainTab.tasks,
    );
  }

  void select(MainTab tab) {
    ref.read(searchCloseRequestProvider.notifier).close();
    ref.read(searchOverlayActiveProvider.notifier).setActive(false);
    if (state != tab) {
      ref.read(taskSearchOriginProvider.notifier).clear();
      ref.read(calendarCollapseRequestProvider.notifier).close();
    }
    state = tab;
    _preferences.setString(_storageKey, tab.name);
  }
}

final mainTabProvider = NotifierProvider<MainTabController, MainTab>(
  MainTabController.new,
);

class TaskLocationController extends Notifier<TaskLocation> {
  static const _storageKey = 'tasks.location';
  late SharedPreferences _preferences;

  @override
  TaskLocation build() {
    final preferences = ref.watch(sharedPreferencesProvider);
    _preferences = preferences;
    return decodeTaskLocation(preferences.getString(_storageKey)) ??
        const TaskLocation.today();
  }

  void select(TaskLocation location) {
    ref.read(searchCloseRequestProvider.notifier).close();
    ref.read(searchOverlayActiveProvider.notifier).setActive(false);
    ref.read(taskSearchOriginProvider.notifier).clear();
    state = location;
    _preferences.setString(_storageKey, encodeTaskLocation(location));
  }
}

String encodeTaskLocation(TaskLocation location) {
  return jsonEncode({
    'view': location.view.name,
    if (location.projectId != null) 'projectId': location.projectId,
    if (location.categoryId != null) 'categoryId': location.categoryId,
    if (location.filterId != null) 'filterId': location.filterId,
  });
}

TaskLocation? decodeTaskLocation(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return null;
    final viewName = decoded['view'];
    final view = TaskView.values
        .where((item) => item.name == viewName)
        .firstOrNull;
    if (view == null) return null;
    return TaskLocation(
      view,
      projectId: decoded['projectId'] is String
          ? decoded['projectId'] as String
          : null,
      categoryId: decoded['categoryId'] is String
          ? decoded['categoryId'] as String
          : null,
      filterId: decoded['filterId'] is String
          ? decoded['filterId'] as String
          : null,
    );
  } on FormatException {
    return null;
  }
}

final taskLocationProvider =
    NotifierProvider<TaskLocationController, TaskLocation>(
      TaskLocationController.new,
    );

class ProfileRootState {
  const ProfileRootState({
    this.settingsMode = false,
    this.returnTab = MainTab.tasks,
  });

  final bool settingsMode;
  final MainTab returnTab;
}

class ProfileEntryController extends Notifier<ProfileRootState> {
  @override
  ProfileRootState build() => const ProfileRootState();

  MainTab _visibleTarget(MainTab requested) {
    final configured = ref.read(appPreferencesProvider).mainTabs;
    final visible = configured.isEmpty ? const [MainTab.tasks] : configured;
    if (visible.contains(requested)) return requested;
    return visible.contains(MainTab.tasks) ? MainTab.tasks : visible.first;
  }

  void selectProfile() {
    state = const ProfileRootState(returnTab: MainTab.mine);
  }

  void openSettingsFromDrawer() {
    final current = ref.read(mainTabProvider);
    state = ProfileRootState(
      settingsMode: true,
      returnTab: _visibleTarget(current),
    );
  }

  MainTab closeSettings() {
    final target = _visibleTarget(state.returnTab);
    state = const ProfileRootState();
    return target;
  }

  void reset() {
    if (state.settingsMode || state.returnTab != MainTab.tasks) {
      state = const ProfileRootState();
    }
  }
}

final profileRootProvider =
    NotifierProvider<ProfileEntryController, ProfileRootState>(
      ProfileEntryController.new,
    );

class SearchRequestController extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final taskSearchRequestProvider =
    NotifierProvider<SearchRequestController, int>(SearchRequestController.new);

class SearchOverlayActiveController extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool value) {
    if (state != value) state = value;
  }
}

final searchOverlayActiveProvider =
    NotifierProvider<SearchOverlayActiveController, bool>(
      SearchOverlayActiveController.new,
    );

class SearchCloseRequestController extends Notifier<int> {
  @override
  int build() => 0;

  void close() => state++;
}

final searchCloseRequestProvider =
    NotifierProvider<SearchCloseRequestController, int>(
      SearchCloseRequestController.new,
    );

class TaskSearchOrigin {
  const TaskSearchOrigin({
    required this.location,
    required this.inboxCriteria,
    required this.listCriteria,
    required this.query,
    required this.allLists,
  });

  final TaskLocation location;
  final TaskFilterCriteria inboxCriteria;
  final TaskFilterCriteria listCriteria;
  final String query;
  final bool allLists;
}

class TaskSearchOriginController extends Notifier<TaskSearchOrigin?> {
  @override
  TaskSearchOrigin? build() => null;

  void setOrigin(TaskSearchOrigin? value) {
    state = value;
  }

  void clear() {
    if (state != null) state = null;
  }
}

final taskSearchOriginProvider =
    NotifierProvider<TaskSearchOriginController, TaskSearchOrigin?>(
      TaskSearchOriginController.new,
    );

class SearchOriginRestoreController extends Notifier<int> {
  @override
  int build() => 0;

  void restore() => state++;
}

final searchOriginRestoreRequestProvider =
    NotifierProvider<SearchOriginRestoreController, int>(
      SearchOriginRestoreController.new,
    );

class TaskTagFilterRequest {
  const TaskTagFilterRequest({required this.projectId, required this.tagId});

  final String projectId;
  final String tagId;
}

class TaskTagFilterRequestController extends Notifier<TaskTagFilterRequest?> {
  @override
  TaskTagFilterRequest? build() => null;

  void request(String projectId, String tagId) {
    state = TaskTagFilterRequest(projectId: projectId, tagId: tagId);
  }

  void clear() {
    if (state != null) state = null;
  }
}

final taskTagFilterRequestProvider =
    NotifierProvider<TaskTagFilterRequestController, TaskTagFilterRequest?>(
      TaskTagFilterRequestController.new,
    );

String taskSelectionKey(Task task) => '${task.id}:${task.occurrenceDate ?? ''}';

class TaskSelectionState {
  const TaskSelectionState({
    this.selecting = false,
    this.selectedTasks = const {},
  });

  final bool selecting;
  final Map<String, Task> selectedTasks;

  Set<String> get selectedKeys => selectedTasks.keys.toSet();
}

class TaskSelectionController extends Notifier<TaskSelectionState> {
  @override
  TaskSelectionState build() => const TaskSelectionState();

  void start() {
    state = const TaskSelectionState(selecting: true);
  }

  void exit() {
    if (state.selecting || state.selectedTasks.isNotEmpty) {
      state = const TaskSelectionState();
    }
  }

  void toggle(Task task) {
    if (!state.selecting) return;
    final key = taskSelectionKey(task);
    final next = {...state.selectedTasks};
    if (next.containsKey(key)) {
      next.remove(key);
    } else {
      next[key] = task;
    }
    state = TaskSelectionState(selecting: true, selectedTasks: next);
  }
}

final taskSelectionProvider =
    NotifierProvider<TaskSelectionController, TaskSelectionState>(
      TaskSelectionController.new,
    );

final taskBoardModeProvider = NotifierProvider<TaskBoardModeController, bool>(
  TaskBoardModeController.new,
);

class TaskBoardModeController extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(taskLocationProvider);
    return false;
  }

  void select(bool board) => state = board;
}

class DrawerGestureController extends Notifier<bool> {
  @override
  bool build() => true;

  void setEnabled(bool value) {
    if (state != value) state = value;
  }
}

final drawerGestureEnabledProvider =
    NotifierProvider<DrawerGestureController, bool>(
      DrawerGestureController.new,
    );

class CalendarDrawerBlockController extends Notifier<bool> {
  @override
  bool build() => false;

  void setBlocked(bool value) {
    if (state != value) state = value;
  }
}

final calendarDrawerBlockedProvider =
    NotifierProvider<CalendarDrawerBlockController, bool>(
      CalendarDrawerBlockController.new,
    );

class CalendarExpandedActiveController extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool value) {
    if (state != value) state = value;
  }
}

final calendarExpandedActiveProvider =
    NotifierProvider<CalendarExpandedActiveController, bool>(
      CalendarExpandedActiveController.new,
    );

class CalendarCollapseRequestController extends Notifier<int> {
  @override
  int build() => 0;

  void close() => state++;
}

final calendarCollapseRequestProvider =
    NotifierProvider<CalendarCollapseRequestController, int>(
      CalendarCollapseRequestController.new,
    );

class CalendarFabShapeController extends Notifier<bool> {
  @override
  bool build() => true;

  void setCircle(bool value) {
    if (state != value) state = value;
  }
}

final calendarFabCircleProvider =
    NotifierProvider<CalendarFabShapeController, bool>(
      CalendarFabShapeController.new,
    );

enum CalendarTargetView { month, week, threeDay, day, year, agenda }

class CalendarFocus {
  const CalendarFocus({required this.date, required this.view});

  final DateTime date;
  final CalendarTargetView view;
}

class CalendarFocusController extends Notifier<CalendarFocus?> {
  @override
  CalendarFocus? build() => null;

  void focus(
    DateTime date, {
    CalendarTargetView view = CalendarTargetView.month,
  }) => state = CalendarFocus(
    date: DateTime(date.year, date.month, date.day),
    view: view,
  );

  void clear() => state = null;
}

final calendarFocusProvider =
    NotifierProvider<CalendarFocusController, CalendarFocus?>(
      CalendarFocusController.new,
    );

class CalendarSelectedDateController extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void select(DateTime value) {
    final normalized = DateTime(value.year, value.month, value.day);
    if (state != normalized) state = normalized;
  }
}

final calendarSelectedDateProvider =
    NotifierProvider<CalendarSelectedDateController, DateTime>(
      CalendarSelectedDateController.new,
    );
