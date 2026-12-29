// Checked writes for editable assistant preferences only. Secret values never
// enter this batch. The platform cache updates optimistically, so a failed
// write must invalidate that cache before a retry or a credential lookup.
part of 'agent_controller.dart';

extension _AgentHostPreferences on AgentHostController {
  Future<bool> _writeAgentStrings(Map<String, String> changes) async {
    final before = <String, String?>{};
    try {
      for (final entry in changes.entries) {
        before[entry.key] = _preferences.getString(entry.key);
        if (!await _preferences.setString(entry.key, entry.value)) {
          throw StateError('Preference write rejected');
        }
      }
      return true;
    } catch (_) {
      // SharedPreferences has no transaction. Compensate only affected keys,
      // including a failed call that may already have updated the cache.
      var restored = true;
      for (final key in before.keys.toList().reversed) {
        final old = before[key];
        try {
          final ok = old == null
              ? await _preferences.remove(key)
              : await _preferences.setString(key, old);
          if (!ok) restored = false;
        } catch (_) {
          restored = false;
        }
      }
      try {
        await _preferences.reload();
      } catch (_) {
        restored = false;
      }
      if (_hostRef.mounted) {
        _hostState = _hostState.copyWith(
          error: restored ? '保存失败，请重试' : '保存未完成，请检查本机存储后重试',
        );
      }
      return false;
    }
  }
}
