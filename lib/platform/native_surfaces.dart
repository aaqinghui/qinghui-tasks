import 'dart:convert';

import 'package:flutter/services.dart';

Future<bool> launchExternalUrl(
  String rawUrl, {
  bool allowMailto = false,
}) async {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return false;
  var normalized = trimmed;
  final lower = trimmed.toLowerCase();
  final hasScheme = trimmed.contains('://') || lower.startsWith('mailto:');
  if (!hasScheme) {
    if (RegExp(r'\s').hasMatch(trimmed)) return false;
    normalized = 'https://$normalized';
  }
  final uri = Uri.tryParse(normalized);
  if (uri == null) return false;
  final scheme = uri.scheme.toLowerCase();
  final allowed =
      scheme == 'http' ||
      scheme == 'https' ||
      (allowMailto && scheme == 'mailto');
  if (!allowed) return false;
  if (scheme == 'mailto') {
    if (uri.path.isEmpty || !uri.path.contains('@')) return false;
  } else if (uri.host.isEmpty) {
    return false;
  }
  try {
    final opened = await const MethodChannel(
      'qinghui/native_surfaces',
    ).invokeMethod<bool>('openUrl', {'url': uri.toString()});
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
  });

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
    'taskId': taskId,
    'taskVersion': taskVersion,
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

class NativeSurfaces {
  NativeSurfaces({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('qinghui/native_surfaces') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'launchActionAvailable') {
        _onLaunchActionAvailable?.call();
      } else if (call.method == 'surfaceSyncRequested') {
        _onSurfaceSyncRequested?.call();
      }
      return null;
    });
  }

  final MethodChannel _channel;
  void Function()? _onLaunchActionAvailable;
  void Function()? _onSurfaceSyncRequested;

  void setLaunchActionListener(void Function()? listener) {
    _onLaunchActionAvailable = listener;
  }

  void setSurfaceSyncListener(void Function()? listener) {
    _onSurfaceSyncRequested = listener;
  }

  Future<Map<String, dynamic>> syncReminders(
    List<ReminderEntry> plan, {
    bool requestPermission = false,
    List<ReminderTaskState> taskStates = const [],
  }) async {
    try {
      final result = await _channel.invokeMethod<String>('syncReminders', {
        'plan': jsonEncode(plan.map((entry) => entry.toJson()).toList()),
        'taskStates': jsonEncode(
          taskStates.map((state) => state.toJson()).toList(),
        ),
        'requestPermission': requestPermission,
      });
      if (result == null) return const {'scheduled': 0};
      return Map<String, dynamic>.from(jsonDecode(result) as Map);
    } on MissingPluginException {
      return const {'scheduled': 0, 'unsupported': true};
    } on PlatformException {
      return const {'scheduled': 0, 'failed': true};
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
