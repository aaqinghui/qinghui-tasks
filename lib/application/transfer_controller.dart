// Transfer UI state is local to a data space. Separate calendar projections
// keep user-imported files out of the HTTP subscription cache and assistant.
// Invalidate the visible windows after an atomic import or settings change.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/transfer/transfer_store.dart';
import '../domain/models/external_event.dart';
import '../domain/transfer/ics_codec.dart';
import '../platform/device_calendar_gateway.dart';
import 'organizer_controller.dart';
import 'task_controller.dart';

final transferStoreProvider = Provider(
  (ref) => TransferStore(ref.watch(qhDatabaseProvider)),
);
final fileCalendarsProvider = Provider(
  (ref) => ref.watch(transferStoreProvider).files,
);

/// A read-only calendar projection. Today and Upcoming only request opted-in rows.
typedef CalendarWindow = ({DateTime start, DateTime end, bool tasks});

final deviceChoicesProvider = Provider(
  (ref) => ref.watch(transferStoreProvider).deviceChoices,
);
final deviceEventsProvider = FutureProvider.autoDispose
    .family<List<ExternalEvent>, CalendarWindow>((ref, range) async {
      final choices = ref.watch(deviceChoicesProvider);
      final sources = <String, DeviceSource>{
        for (final e in choices.entries)
          if (e.value.visibility != 'hidden' &&
              (!range.tasks || e.value.visibility == 'tasks'))
            e.key: (name: e.value.name, color: e.value.color),
      };
      if (sources.isEmpty) return [];
      if (!await DeviceCalendarGateway.allowed()) {
        if (ref.mounted) {
          ref.read(transferStoreProvider).setDevices({});
          ref.invalidate(deviceChoicesProvider);
        }
        return [];
      }
      return DeviceCalendarGateway.events(sources, range.start, range.end);
    });

final calendarWindowProvider = Provider.autoDispose
    .family<
      ({List<ExternalEvent> events, List<String> errors}),
      CalendarWindow
    >((ref, range) {
      final errors = <String>[];
      final events = <ExternalEvent>[];
      final devices = ref.watch(deviceEventsProvider(range));
      if (devices case AsyncData(:final value)) events.addAll(value);
      if (devices.hasError) errors.add('本地日历读取失败，请检查权限或缩小范围');
      for (final file in ref.watch(fileCalendarsProvider)) {
        if (file.visibility == 'hidden' ||
            range.tasks && file.visibility != 'tasks') {
          continue;
        }
        try {
          events.addAll(
            IcsCodec.parse(file.content).events(
              range.start,
              range.end,
              id: 'file:${file.id}',
              name: file.name,
              color: file.color,
            ),
          );
        } on FormatException catch (e) {
          errors.add('${file.name} · ${e.message}');
        }
      }
      events.sort((a, b) {
        final date = a.startDate.compareTo(b.startDate);
        return date != 0
            ? date
            : (a.startTimeMinutes ?? -1).compareTo(b.startTimeMinutes ?? -1);
      });
      return (events: events, errors: errors);
    });
final fileEventsProvider = Provider.autoDispose
    .family<List<ExternalEvent>, CalendarWindow>(
      (ref, range) => ref.watch(calendarWindowProvider(range)).events,
    );

void refreshTransfer(WidgetRef ref) {
  ref.read(taskControllerProvider.notifier).refresh();
  ref.read(organizerControllerProvider.notifier).refresh();
  ref.invalidate(fileCalendarsProvider);
}
