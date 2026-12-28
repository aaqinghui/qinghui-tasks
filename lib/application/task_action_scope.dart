// Dialogs and completion notices can outlive the page that started them.
// Revalidate the session and database on both sides of asynchronous selection.
// No account information is stored beyond the lifetime of this callback.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/repositories/task_repository.dart';
import 'sync_controller.dart';
import 'task_controller.dart';

/// Identifies the local store and account in which a UI action began.
class TaskActionScope {
  TaskActionScope(this.container)
    : repository = container.read(taskRepositoryProvider),
      _session = _identity(container.read(syncControllerProvider));
  final ProviderContainer container;
  final TaskRepository repository;
  final Object _session;
  static Object _identity(SyncViewState s) =>
      (s.serverUrl, s.workspaceId, s.email, s.token);
  bool get current =>
      identical(container.read(taskRepositoryProvider), repository) &&
      _session == _identity(container.read(syncControllerProvider));
  TaskController get commands =>
      container.read(taskControllerProvider.notifier);
}
