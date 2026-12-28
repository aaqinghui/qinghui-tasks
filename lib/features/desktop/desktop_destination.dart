// Desktop shortcuts open isolated destinations above the user's current tab.
// Card actions require the active host guard and a newly resolved source.
// Dates on moved recurring rows are display coordinates, not write identities.
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qinghui_tasks/design/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../application/desktop_controller.dart';
import '../../application/desktop_input.dart';
import '../../application/navigation_controller.dart';
import '../../application/task_controller.dart';
import '../../data/desktop_store.dart';
import '../../design/generated/qh_tokens.dart';
import '../../design/qh_theme.dart';
import '../../domain/models/desktop_widget.dart';
import '../../domain/models/task.dart';
import '../../domain/models/task_draft.dart';
import '../../domain/services/desktop_projection.dart';
import '../../domain/services/local_date.dart';
import '../../domain/services/recurrence.dart';
import '../../domain/services/task_definition.dart';
import '../assistant/assistant_page.dart';
import '../calendar/calendar_page.dart';
import '../tasks/quick_add_sheet.dart';
import '../tasks/task_editor_sheet.dart';
import 'desktop_settings.dart';

/// A launch id is supplied by the durable native queue, never by an external URI.
class DesktopRoutes {
  final _active = <String, Future<void>>{};
  Future<void> open(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> action,
  ) async {
    final controller = ref.read(desktopControllerProvider.notifier);
    await controller.refresh(force: false);
    if (!context.mounted) return;
    // Only an authenticated open can reuse the shared input. Editing two
    // assistant cards must still address two independent placements.
    final state = ref.read(desktopControllerProvider);
    final card = state.find(action['key'] ?? '');
    final composer =
        action['kind'] == 'assistant' &&
        action['target'] == 'open' &&
        card?.config?.kind == DeskKind.assistant &&
        card!.host.guard == action['guard'] &&
        state.scope == controller.scope;
    final key = composer ? 'assistant' : jsonEncodeKey(action);
    if (_active.containsKey(key)) {
      if (composer) ref.read(desktopComposerFocusProvider).value++;
      return;
    }
    // Navigation starts synchronously. Acknowledge once mounted, never hold
    // the native queue for the lifetime of a page or the keyboard.
    final route = _present(context, ref, action);
    _active[key] = route;
    unawaited(
      route
          .catchError((Object _) {
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('小组件操作未能完成，请重试')));
            }
          })
          .whenComplete(() {
            if (identical(_active[key], route)) _active.remove(key);
          }),
    );
    await WidgetsBinding.instance.endOfFrame;
  }

  String jsonEncodeKey(Map<String, dynamic> action) => [
    for (final k in ['key', 'target', 'taskId', 'occurrenceDate', 'date'])
      Uri.encodeComponent(action[k]?.toString() ?? ''),
  ].join('/');
}

Future<void> _present(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> action,
) async {
  final controller = ref.read(desktopControllerProvider.notifier);
  if (!context.mounted) return;
  final state = ref.read(desktopControllerProvider);
  final card = state.find(action['key'] ?? '');
  final nav = Navigator.of(context);
  void notice(String text) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  if (card == null ||
      state.scope != controller.scope ||
      card.host.kind.name != action['kind']) {
    notice('请重新确认桌面小组件');
    return;
  }
  final c = card.config;
  final target = action['target'];
  if (target == 'check') return;
  if (target == 'edit' || c == null) {
    if (action['identifyId'] is String && action['identifyId'] != '') {
      unawaited(
        controller
            .identify(card, stop: true, expected: action['identifyId'])
            .catchError((Object _) {}),
      );
    }
    final claim = state.candidates.any((e) => e.key == card.id);
    await openDeskEditor(
      context,
      claim ? state.draft! : card.initial,
      card: card,
      claim: claim,
    );
    return;
  }
  if (action['guard'] != card.host.guard &&
      !(action['guard'] == '' && c.flag('legacy') && target == 'open')) {
    notice('小组件已更新，请重新操作');
    return;
  }
  final now = DateTime.now();
  final today = dateOnly(now);
  final projection = ref.read(desktopProjectionProvider);
  final view = projection.view(c, now);
  if (view.invalid) {
    await openDeskEditor(context, c, card: card);
    return;
  }
  if (target == 'add' || c.kind == DeskKind.quickAdd) {
    if (!c.showAdd && c.kind != DeskKind.quickAdd) return;
    var project = projection.input(c);
    String? category;
    DateTime? due = c.kind == DeskKind.today || c.kind == DeskKind.fiveDays
        ? today
        : null;
    if (c.flag('legacy') && c.kind == DeskKind.quickAdd) {
      final tab = ref.read(mainTabProvider);
      final location = ref.read(taskLocationProvider);
      if (tab == MainTab.calendar) due = ref.read(calendarSelectedDateProvider);
      if (tab == MainTab.tasks) {
        project = location.view == TaskView.project
            ? location.projectId
            : 'inbox';
        if (location.view == TaskView.category) category = location.categoryId;
        if (location.view == TaskView.today) due = today;
        if (location.view == TaskView.upcoming) due = addCalendarDays(today, 1);
      }
    }
    if (project == null || !projection.projects.containsKey(project)) {
      await openDeskEditor(context, c, card: card);
      return;
    }
    final originalScope = controller.scope;
    final categories = ref.read(taskControllerProvider).categories;
    if (!categories.any((item) => item.id == category)) {
      category = categories.firstOrNull?.id;
    }
    if (c.kind == DeskKind.fiveDays) {
      unawaited(
        nav.push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: SafeArea(
                child: CalendarPage(
                  desktopFocus: CalendarFocus(
                    date: today,
                    view: CalendarTargetView.week,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    await showQuickAddSheet(
      context,
      initialDraft: TaskDraft(
        title: '',
        projectId: project,
        categoryId: category ?? 'life',
        dueDate: due,
      ),
      desktopInput: DesktopInput(
        scope: originalScope,
        projectId: project,
        tagId: c.source == 'tag' ? c.sourceId : null,
        onSaved: (task) {
          if (!context.mounted || originalScope != controller.scope) return;
          final data = ref.read(desktopProjectionProvider);
          if (c.kind == DeskKind.list &&
              !data.view(c, DateTime.now()).tasks.any((t) => t.id == task.id)) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('已保存到 ${data.projects[task.projectId] ?? '清单'}'),
                action: SnackBarAction(
                  label: '查看',
                  onPressed: () {
                    if (context.mounted && originalScope == controller.scope) {
                      showTaskEditor(context, task.id);
                    }
                  },
                ),
              ),
            );
          }
        },
      ),
    );
    return;
  }
  if (c.kind == DeskKind.assistant) {
    await nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Align(alignment: Alignment.centerLeft, child: BackButton()),
                Expanded(child: AssistantPage(fromDesktop: true)),
              ],
            ),
          ),
        ),
      ),
    );
    if (context.mounted) ref.read(desktopDraftReturnProvider).value++;
    return;
  }
  if (target == 'retry' || target == 'task') {
    if (c.private) return;
    final id = action['taskId'];
    final occurrence = action['occurrenceDate'];
    final date = parseIsoDate(action['date']) ?? today;
    final rows = c.kind.large ? projection.range(date, date) : view.tasks;
    final task = rows
        .where((t) => t.id == id && t.occurrenceDate == occurrence)
        .firstOrNull;
    if (task == null ||
        taskOccurrenceKey(task) != action['definitionKey'] ||
        (!task.repeats && task.version != action['version'])) {
      notice('任务已变化，已刷新小组件');
      return;
    }
    if (target == 'task') {
      await _openRow(context, ref, task, card);
      return;
    }
    if (!c.kind.isList || !task.isOpen || task.repeats && occurrence == null) {
      return;
    }
    // A retry route cannot be used as a write intent. The native queue was
    // drained first. If enqueue failed, require an explicit in-app decision.
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认完成任务？'),
        content: Text(task.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('完成'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    final ok = await controller.confirmCompletion(card, task);
    if (!ok) notice('任务已变化，请重新确认');
    return;
  }
  if (c.kind.large) {
    final date = parseIsoDate(action['date']) ?? today;
    final mode = target == 'date'
        ? CalendarTargetView.day
        : c.kind == DeskKind.fiveDays
        ? CalendarTargetView.week
        : CalendarTargetView.month;
    await nav.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: SafeArea(
            child: CalendarPage(
              desktopFocus: CalendarFocus(date: date, view: mode),
            ),
          ),
        ),
      ),
    );
    return;
  }
  if (c.kind == DeskKind.nextTask && view.tasks.isNotEmpty) {
    await _openRow(context, ref, view.tasks.first, card);
    return;
  }
  await nav.push(
    MaterialPageRoute<void>(builder: (_) => _DesktopRows(card: card)),
  );
}

Future<void> _openRow(
  BuildContext context,
  WidgetRef ref,
  Task task,
  DeskCard card,
) async {
  final config = card.config!;
  final container = ProviderScope.containerOf(context, listen: false);
  final initial = container.read(desktopControllerProvider);
  final projection = container.read(desktopProjectionProvider);
  final frozen = projection.byId[task.id];
  if (frozen == null || frozen.hasUnsupportedRule) return;
  var occurrence = task.occurrenceDate;
  bool active() {
    if (!context.mounted) return false;
    final state = container.read(desktopControllerProvider);
    if (state.scope != initial.scope ||
        state.find(card.id)?.host.guard != card.host.guard) {
      return false;
    }
    final live = container.read(desktopProjectionProvider);
    final parent = live.byId[task.id];
    if (parent == null) return false;
    final key = occurrence;
    if (key == null) {
      return live
          .view(config, DateTime.now())
          .tasks
          .any((e) => e.id == task.id);
    }
    final original = parseIsoDate(key);
    final row = original == null
        ? null
        : RecurrenceProjector.occurrenceAt(parent, original);
    return row != null &&
        taskOccurrenceKeyFor(parent, key) ==
            taskOccurrenceKeyFor(frozen, key) &&
        live.acceptsInstance(config, row, DateTime.now());
  }

  if (!task.repeats) {
    if (active() || config.kind.large) {
      await showTaskEditor(
        context,
        task.id,
        reviewActive: () => config.kind.large
            ? container
                      .read(desktopControllerProvider)
                      .find(card.id)
                      ?.host
                      .guard ==
                  card.host.guard
            : active(),
      );
    }
    return;
  }

  if (occurrence == null) {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
      initialDate: dateOnly(DateTime.now()),
      helpText: '选择哪一次',
    );
    if (date == null || !context.mounted) return;
    if (!active()) return;
    final live = container.read(desktopProjectionProvider);
    final options = live
        .range(date, date)
        .where(
          (e) =>
              e.id == task.id &&
              e.occurrenceDate != null &&
              live.acceptsInstance(config, e, DateTime.now()),
        )
        .toList();
    if (options.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('当天没有可用的实例，请换个日期')));
      return;
    }
    occurrence = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('选择哪一次')),
          for (final o in options)
            ListTile(
              title: Text('${isoDate(date)} ${projection.timeLabel(o, date)}'),
              subtitle: Text('原日期 · ${o.occurrenceDate}'),
              onTap: () => Navigator.pop(ctx, o.occurrenceDate),
            ),
          ListTile(title: const Text('取消'), onTap: () => Navigator.pop(ctx)),
        ],
      ),
    );
  }
  if (!context.mounted || occurrence == null) return;
  if (!active()) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('任务已变化，请重新选择')));
    return;
  }
  await showTaskOccurrenceActions(
    context,
    taskId: task.id,
    occurrenceDate: occurrence,
    reviewActive: active,
  );
}

class _DesktopRows extends ConsumerWidget {
  const _DesktopRows({required this.card});
  final DeskCard card;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(desktopControllerProvider).find(card.id);
    if (current?.host.guard != card.host.guard) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('小组件已变化')),
      );
    }
    final c = card.config!;
    final data = ref.watch(desktopProjectionProvider);
    final now = DateTime.now();
    final view = data.view(c, now);
    final rows = view.tasks;
    final progress = c.kind == DeskKind.dayProgress;
    final colors = QhPalette.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(view.title)),
      body: SafeArea(
        child: rows.isEmpty
            ? Center(
                child: Text(
                  view.invalid
                      ? '请重新选择来源'
                      : progress
                      ? '暂无安排'
                      : '暂无待办',
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(QhSpacing.sm),
                itemCount: rows.length + (progress ? 1 : 0),
                itemBuilder: (context, index) {
                  if (progress && index == 0) {
                    return Card(
                      child: ListTile(
                        leading: CircularProgressIndicator(
                          value: view.done / rows.length,
                        ),
                        title: Text('已完成 ${view.done}/${rows.length}'),
                      ),
                    );
                  }
                  final task = rows[index - (progress ? 1 : 0)];
                  final detail = [
                    data.projects[task.projectId] ?? '',
                    data.timeLabel(task, dateOnly(now)),
                  ].where((s) => s.isNotEmpty).join(' · ');
                  return ListTile(
                    key: ValueKey(desktopTaskKey(task)),
                    leading: Icon(
                      task.completed
                          ? Symbols.check_circle_rounded
                          : Symbols.radio_button_unchecked_rounded,
                      color: task.completed ? colors.green : colors.primary,
                    ),
                    title: Text(task.title),
                    subtitle: Text(detail),
                    onTap: () => _openRow(context, ref, task, card),
                  );
                },
              ),
      ),
    );
  }
}
