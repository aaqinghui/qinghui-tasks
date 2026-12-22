// Task search visibility and query lifecycle.
// Shares the parent library so private state and callbacks stay private.
// Existing layout, action order and navigation semantics are preserved.
part of 'task_page.dart';

extension _TaskPageSearchState on _TaskPageState {
  void _openSearch() {
    if (!mounted) return;
    ref.read(searchOverlayActiveProvider.notifier).setActive(true);
    _updateState(() => _searchOpen = true);
  }

  void _closeSearch() {
    _searchController.clear();
    ref.read(searchOverlayActiveProvider.notifier).setActive(false);
    _updateState(() {
      _searchOpen = false;
      _query = '';
      _searchAllLists = true;
    });
  }
}
