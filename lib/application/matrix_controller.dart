// Matrix views listen for dataset refreshes and local-calendar boundaries.
// Midnight is scheduled in wall time. The periodic check also covers clock
// changes while a foreground app stays mounted across a timezone transition.
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import '../data/repositories/matrix_rule_repository.dart';
import '../domain/services/local_date.dart';
import '../domain/services/matrix.dart';
import 'organizer_controller.dart';
import 'matrix_agent_tools.dart';

import 'task_controller.dart';

/// Event from a successful local assistant write, never a remote replay.
typedef MatrixSaveNotice = ({String space, int revision, String message});
final matrixSaveProvider =
    NotifierProvider<MatrixSaveEvents, MatrixSaveNotice?>(MatrixSaveEvents.new);

class MatrixSaveEvents extends Notifier<MatrixSaveNotice?> {
  @override
  MatrixSaveNotice? build() => null;
  void publish(String space, int revision, String message) {
    state = (space: space, revision: revision, message: message);
  }
}

final matrixSourceProvider = Provider<ValueNotifier<MatrixAgentSource?>>((ref) {
  final source = ValueNotifier<MatrixAgentSource?>(null);
  ref.onDispose(source.dispose);
  return source;
});
final matrixStateProvider = Provider<MatrixState>((ref) {
  ref.watch(taskControllerProvider);
  return ref.watch(taskRepositoryProvider).matrix.read();
});
final matrixCatalogProvider = Provider<MatrixCatalog>((ref) {
  final projects = ref.watch(taskControllerProvider.select((s) => s.projects));
  final categories = ref.watch(
    taskControllerProvider.select((s) => s.categories),
  );
  final tags = ref.watch(organizerControllerProvider.select((s) => s.tags));
  return MatrixCatalog.from(projects, categories, tags);
});
final matrixTodayProvider = NotifierProvider<MatrixToday, DateTime>(
  MatrixToday.new,
);

class MatrixToday extends Notifier<DateTime> {
  Timer? _midnight;
  String _zone = '';
  @override
  DateTime build() {
    final observer = AppLifecycleListener(onResume: refresh);
    final check = Timer.periodic(const Duration(minutes: 1), (_) => refresh());
    ref.onDispose(() {
      observer.dispose();
      check.cancel();
      _midnight?.cancel();
    });
    final now = DateTime.now();
    _schedule(now);
    return dateOnly(now);
  }

  void _schedule(DateTime now) {
    _zone = now.timeZoneName + now.timeZoneOffset.toString();
    _midnight?.cancel();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      refresh,
    );
  }

  void refresh() {
    final now = DateTime.now();
    final today = dateOnly(now);
    final zone = now.timeZoneName + now.timeZoneOffset.toString();
    if (state != today || _zone != zone) {
      state = today;
      ref.invalidate(matrixCatalogProvider);
    }
    _schedule(now);
  }
}
