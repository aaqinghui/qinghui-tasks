// Versioned Dart port for native reminders, widget snapshots and launch actions.
// Native code only stores intents/plans; task rules stay in Dart and every
// result is inspectable so registration failures can be surfaced to the user.
import 'dart:convert';

import '../domain/services/external_url.dart';

import 'package:flutter/services.dart';

Future<bool> launchExternalUrl(
  String rawUrl, {
  bool allowMailto = false,
}) async {
  final normalized = normalizeExternalUrl(rawUrl, allowMailto: allowMailto);
  if (normalized == null) return false;
  try {
    final opened = await const MethodChannel(
      'qinghui/native_surfaces',
    ).invokeMethod<bool>('openUrl', {'url': normalized});
    return opened ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}

Future<int?> readSystemAccentColor() async {
  try {
    return await const MethodChannel(
      'qinghui/native_surfaces',
    ).invokeMethod<int>('systemAccentColor');
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

Future<Map<String, dynamic>?> readSystemDynamicScheme() async {
  try {
    final result = await const MethodChannel(
      'qinghui/native_surfaces',
    ).invokeMethod<Map<Object?, Object?>>('systemDynamicScheme');
    if (result == null) return null;
    return {
      for (final entry in result.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

Future<String?> readSystemTimezone() async {
  try {
    return await const MethodChannel(
      'qinghui/native_surfaces',
    ).invokeMethod<String>('systemTimezone');
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

class ReminderEntry {
  const ReminderEntry({
    required this.id,
    required this.taskId,
    required this.taskVersion,
    required this.triggerAtUtcMs,
    required this.title,
    required this.body,
    required this.dataSpaceId,
    required this.writerGeneration,
    this.occurrenceDate,
    this.definitionKey = '',
  }) : habitId = null;

  const ReminderEntry.habit({
    required this.id,
    required this.habitId,
    required this.triggerAtUtcMs,
    required this.dataSpaceId,
    required this.writerGeneration,
    required this.occurrenceDate,
    required this.definitionKey,
  }) : taskId = '',
       taskVersion = 0,
       title = '清辉清单',
       body = '你有习惯待打卡';
  final String? habitId;
  final String id;
  final String taskId;
  final int taskVersion;
  final int triggerAtUtcMs;
  final String title;
  final String body;
  final String dataSpaceId;
  final int writerGeneration;
  final String? occurrenceDate;
  final String definitionKey;

  Map<String, Object?> toJson() => {
    'id': id,
    if (habitId != null) ...{
      'kind': 'habit',
      'habitId': habitId,
    } else ...{
      'taskId': taskId,
      'taskVersion': taskVersion,
    },
    'triggerAtUtcMs': triggerAtUtcMs,
    'title': title,
    'body': body,
    'dataSpaceId': dataSpaceId,
    'writerGeneration': writerGeneration,
    if (occurrenceDate != null) 'occurrenceDate': occurrenceDate,
    'definitionKey': definitionKey,
  };
}

class NativeTaskCommand {
  const NativeTaskCommand({
    required this.commandId,
    required this.type,
    required this.taskId,
    this.expectedVersion,
    required this.issuedAtMs,
    this.dataSpaceId = '',
    this.writerGeneration = 0,
    this.occurrenceDate,
    this.definitionKey = '',
  });

  factory NativeTaskCommand.fromJson(Map<String, dynamic> json) {
    return NativeTaskCommand(
      commandId: json['commandId'] as String,
      type: json['type'] as String,
      taskId: json['taskId'] as String,
      expectedVersion: json['expectedVersion'] as int?,
      issuedAtMs: json['issuedAtMs'] as int? ?? 0,
      dataSpaceId: json['dataSpaceId'] as String? ?? '',
      writerGeneration: json['writerGeneration'] as int? ?? 0,
      occurrenceDate: json['occurrenceDate'] as String?,
      definitionKey: json['definitionKey'] as String? ?? '',
    );
  }

  final String commandId;
  final String type;
  final String taskId;
  final int? expectedVersion;
  final int issuedAtMs;
  final String dataSpaceId;
  final int writerGeneration;
  final String? occurrenceDate;
  final String definitionKey;
}

class ReminderTaskState {
  const ReminderTaskState({
    required this.taskId,
    required this.definitionKey,
    required this.dataSpaceId,
    required this.writerGeneration,
    this.occurrenceDate,
  });

  final String taskId;
  final String? occurrenceDate;
  final String definitionKey;
  final String dataSpaceId;
  final int writerGeneration;

  String get key => '$taskId|${occurrenceDate ?? ''}';

  Map<String, Object?> toJson() => {
    'taskId': taskId,
    if (occurrenceDate != null) 'occurrenceDate': occurrenceDate,
    'definitionKey': definitionKey,
    'dataSpaceId': dataSpaceId,
    'writerGeneration': writerGeneration,
  };
}

/// Method-channel bridge for reminders, widgets, launch actions and diagnostics.
class NativeSurfaces {
  NativeSurfaces({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('qinghui/native_surfaces') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'launchActionAvailable') {
        _onLaunchActionAvailable?.call();
      } else if (call.method == 'desktopRefresh') {
        onDesktopRefresh?.call();
      } else if (call.method == 'surfaceSyncRequested') {
        _onSurfaceSyncRequested?.call();
      } else if (call.method == 'systemDynamicSchemeChanged') {
        _onSystemDynamicSchemeChanged?.call();
      }
      return null;
    });
  }

  final MethodChannel _channel;
  void Function()? _onLaunchActionAvailable;
  void Function()? _onSurfaceSyncRequested;
  void Function()? onDesktopRefresh;
  void Function()? _onSystemDynamicSchemeChanged;

  void setLaunchActionListener(void Function()? listener) {
    _onLaunchActionAvailable = listener;
  }

  void setSurfaceSyncListener(void Function()? listener) {
    _onSurfaceSyncRequested = listener;
  }

  void setSystemDynamicSchemeListener(void Function()? listener) {
    _onSystemDynamicSchemeChanged = listener;
  }

  int _planRevision = 0;
  Future<Map<String, dynamic>> syncReminders(
    List<ReminderEntry> plan, {
    bool requestPermission = false,
    List<ReminderTaskState> taskStates = const [],
  }) async {
    final revision = ++_planRevision;
    try {
      var legacy = false;
      if (plan.any((item) => item.habitId != null)) {
        try {
          legacy =
              await _channel.invokeMethod<bool>('supportsHabitReminders') !=
              true;
        } on MissingPluginException {
          legacy = true;
        } on PlatformException {
          legacy = true;
        }
      }
      final sent = legacy ? plan.where((e) => e.habitId == null) : plan;
      if (revision != _planRevision) return const {'superseded': true};
      final result = await _channel.invokeMethod<String>('syncReminders', {
        'planRevision': revision,
        'plan': jsonEncode(sent.map((entry) => entry.toJson()).toList()),
        'taskStates': jsonEncode(
          taskStates.map((state) => state.toJson()).toList(),
        ),
        'requestPermission': requestPermission,
      });
      if (revision != _planRevision) return const {'superseded': true};
      final report = result == null
          ? <String, dynamic>{'unknown': 1}
          : Map<String, dynamic>.from(jsonDecode(result) as Map);
      if (report['planRevision'] != null &&
          report['planRevision'] != revision) {
        return const {'unknown': 1, 'error': 'stale_receipt'};
      }
      final receipts = report['receipts'];
      if (receipts is List) {
        final unresolved = <String>{};
        for (final row in receipts) {
          if (row is! Map || row['logicalId'] is! String) {
            report['unknown'] = 1;
            continue;
          }
          final status = row['result'];
          if (status == 'unknown' ||
              status == 'cancelFailed' ||
              status == 'scheduleFailed' ||
              status == 'failed') {
            unresolved.add(row['logicalId'] as String);
            report[status == 'scheduleFailed' || status == 'failed'
                    ? 'failed'
                    : status as String] =
                1;
          } else if (!const {
            'scheduled',
            'retained',
            'cancelled',
            'deferred',
            'denied',
          }.contains(status)) {
            report['unknown'] = 1;
          }
        }
        report['pendingIds'] = unresolved.toList();
      }
      if (legacy) report['habitUnsupported'] = true;
      return report;
    } on MissingPluginException {
      return const {'scheduled': 0, 'unsupported': true};
    } on PlatformException {
      return revision == _planRevision
          ? const {'scheduled': 0, 'failed': true}
          : const {'superseded': true};
    } on FormatException {
      return const {'unknown': 1};
    } on TypeError {
      return const {'unknown': 1};
    }
  }

  Future<List<NativeTaskCommand>> consumeTaskCommands() async {
    try {
      final result = await _channel.invokeMethod<String>('consumeTaskCommands');
      if (result == null || result.isEmpty) return const [];
      final values = jsonDecode(result) as List<dynamic>;
      return values
          .map(
            (value) => NativeTaskCommand.fromJson(
              Map<String, dynamic>.from(value as Map),
            ),
          )
          .toList(growable: false);
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<void> ackTaskCommand(String commandId) async {
    try {
      await _channel.invokeMethod<void>('ackTaskCommand', {
        'commandId': commandId,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }

  Future<bool> syncWidgetSnapshot(String snapshotJson) async {
    try {
      final supported = await _channel.invokeMethod<bool>(
        'syncWidgetSnapshot',
        {'snapshot': snapshotJson},
      );
      return supported ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<Map<String, dynamic>?> consumeLaunchAction() async {
    try {
      final raw = await _channel.invokeMethod<String>('consumeLaunchAction');
      if (raw == null || raw.isEmpty) return null;
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> ackLaunchAction(String? launchId) async {
    if (launchId == null || launchId.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('ackLaunchAction', {
        'launchId': launchId,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}
