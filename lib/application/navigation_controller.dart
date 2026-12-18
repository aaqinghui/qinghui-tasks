import 'package:flutter_riverpod/flutter_riverpod.dart';

enum MainTab { tasks, matrix, calendar, mine, assistant }

enum TaskView { today, inbox, upcoming, all, project, filter }

class TaskLocation {
  const TaskLocation(this.view, {this.projectId, this.filterId});

  const TaskLocation.today() : this(TaskView.today);
  const TaskLocation.inbox() : this(TaskView.inbox);
  const TaskLocation.upcoming() : this(TaskView.upcoming);
  const TaskLocation.all() : this(TaskView.all);
  const TaskLocation.project(String id) : this(TaskView.project, projectId: id);
  const TaskLocation.filter(String id) : this(TaskView.filter, filterId: id);

  final TaskView view;
  final String? projectId;
  final String? filterId;

  @override
  bool operator ==(Object other) {
    return other is TaskLocation &&
        other.view == view &&
        other.projectId == projectId &&
        other.filterId == filterId;
  }

  @override
  int get hashCode => Object.hash(view, projectId, filterId);
}

class MainTabController extends Notifier<MainTab> {
  @override
  MainTab build() => MainTab.tasks;

  void select(MainTab tab) => state = tab;
}

final mainTabProvider = NotifierProvider<MainTabController, MainTab>(
  MainTabController.new,
);

class TaskLocationController extends Notifier<TaskLocation> {
  @override
  TaskLocation build() => const TaskLocation.today();

  void select(TaskLocation location) => state = location;
}

final taskLocationProvider =
    NotifierProvider<TaskLocationController, TaskLocation>(
      TaskLocationController.new,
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
