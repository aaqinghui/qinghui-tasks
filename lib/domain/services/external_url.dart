// Normalization rules for links opened from tasks, assistant markdown and
// read-only external calendar events. Only browser-safe and optional mailto
// schemes are returned; invalid or ambiguous values fail closed.

/// Returns a normalized http/https (or optional mailto) URL, or `null`.
///
/// Scheme-less values are promoted to HTTPS so single-label hosts and
/// `localhost:8080` keep working without forwarding arbitrary URI schemes.
String? normalizeExternalUrl(String raw, {bool allowMailto = false}) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || RegExp(r'\s').hasMatch(trimmed)) return null;
  final lower = trimmed.toLowerCase();
  final hasScheme = trimmed.contains('://') || lower.startsWith('mailto:');
  final candidate = hasScheme ? trimmed : 'https://$trimmed';
  final Uri parsed;
  try {
    parsed = Uri.parse(candidate);
  } on FormatException {
    return null;
  }
  final scheme = parsed.scheme.toLowerCase();
  if (scheme == 'mailto') {
    if (!allowMailto || parsed.path.isEmpty || !parsed.path.contains('@')) {
      return null;
    }
    return parsed.replace(scheme: 'mailto').toString();
  }
  if (scheme != 'http' && scheme != 'https') return null;
  if (parsed.host.isEmpty) return null;
  return parsed.replace(scheme: scheme).toString();
}
