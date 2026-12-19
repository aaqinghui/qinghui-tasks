import 'package:flutter/services.dart';

abstract class AgentCredentialStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class PlatformAgentCredentialStore implements AgentCredentialStore {
  PlatformAgentCredentialStore({
    MethodChannel channel = const MethodChannel('qinghui/agent_credentials'),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<String?> read(String key) async {
    final value = await _channel.invokeMethod<String>('read', {'key': key});
    return value?.trim().isEmpty == true ? null : value;
  }

  @override
  Future<void> write(String key, String value) {
    return _channel.invokeMethod<void>('write', {'key': key, 'value': value});
  }

  @override
  Future<void> delete(String key) {
    return _channel.invokeMethod<void>('delete', {'key': key});
  }
}

class MemoryAgentCredentialStore implements AgentCredentialStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}
