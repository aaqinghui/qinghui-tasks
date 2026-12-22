// Runtime system timezone discovery and IANA validation.
// Platform startup supplies the current IANA id; tests fall back to TZ or the
// local offset without hard-coding Asia/Shanghai for other users.
import 'dart:io';

import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

String? _configuredTimezoneId;
bool _timezoneDatabaseReady = false;

void _ensureTimezoneDatabase() {
  if (_timezoneDatabaseReady) return;
  timezone_data.initializeTimeZones();
  _timezoneDatabaseReady = true;
}

/// Validates an IANA timezone id against the bundled tz database.
bool isValidTimezoneId(String? value) {
  final normalized = value?.trim() ?? '';
  if (normalized.isEmpty || normalized.length > 64) return false;
  _ensureTimezoneDatabase();
  try {
    timezone.getLocation(normalized);
    return true;
  } on timezone.LocationNotFoundException {
    return false;
  } on ArgumentError {
    return false;
  }
}

/// Stores the platform IANA timezone read once at app startup.
void configureSystemTimezone(String? value) {
  final normalized = value?.trim() ?? '';
  if (normalized.isEmpty || !isValidTimezoneId(normalized)) return;
  _configuredTimezoneId = normalized;
}

/// Returns the current IANA timezone id with safe fallbacks for host tests.
String systemTimezoneId() {
  final configured = _configuredTimezoneId;
  if (configured != null) return configured;
  final environment = Platform.environment['TZ']?.trim() ?? '';
  final envName = environment.startsWith(':')
      ? environment.substring(1)
      : environment;
  if (isValidTimezoneId(envName)) {
    _configuredTimezoneId = envName;
    return envName;
  }
  final localName = DateTime.now().timeZoneName.trim();
  if (isValidTimezoneId(localName)) {
    _configuredTimezoneId = localName;
    return localName;
  }
  final offset = DateTime.now().timeZoneOffset;
  if (offset == Duration.zero) return 'UTC';
  final hours = offset.inHours;
  final sign = hours > 0 ? '-' : '+';
  final candidate = 'Etc/GMT$sign${hours.abs()}';
  return isValidTimezoneId(candidate) ? candidate : 'UTC';
}

/// Test hook that clears the cached platform timezone between cases.
void resetSystemTimezoneForTesting() {
  _configuredTimezoneId = null;
}
