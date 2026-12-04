/// Takes out of free-form text what must never reach a support email:
/// email addresses, sign-in tokens and long ids, glucose values and the
/// person's name in file paths.
///
/// It runs over every line of the diagnostics log before the log goes
/// into a report. The log is written to hold none of these by design;
/// this is the second line of defence for error text that came from
/// elsewhere (a server, the system).
String redact(String text) {
  var out = text;
  for (final (pattern, replacement) in _rules) {
    out = out.replaceAllMapped(pattern, replacement);
  }
  return out;
}

final _rules = <(RegExp, String Function(Match))>[
  // A bearer or JWT token, whatever its length.
  (
    RegExp(r'\b(Bearer|Token)\s+\S+', caseSensitive: false),
    (m) => '${m[1]} [token]',
  ),
  (
    RegExp(r'\beyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+(\.[A-Za-z0-9_\-]*)?'),
    (_) => '[token]',
  ),
  // A key=value or "key": "value" pair whose key names a secret.
  (
    RegExp(
      r'''(["']?\b(?:password|passwd|token|secret|auth\w*|api[_-]?key|session\w*|cookie|patient\w*|account\w*)["']?\s*[:=]\s*)("[^"]*"|'[^']*'|[^\s,;&}]+)''',
      caseSensitive: false,
    ),
    (m) => '${m[1]}[redacted]',
  ),
  (
    RegExp(r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}'),
    (_) => '[email]',
  ),
  (
    RegExp(
      r'\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
      r'[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b',
    ),
    (_) => '[id]',
  ),
  // Home folders on a computer or simulator: /Users/<name>/, /home/<name>/.
  (RegExp(r'/(Users|home)/[^/\s]+'), (m) => '/${m[1]}/[user]'),
  // Glucose values: a number next to its unit.
  (
    RegExp(r'\d+(?:[.,]\d+)?\s*(mg/dl|mmol/l)', caseSensitive: false),
    (m) => '[value] ${m[1]}',
  ),
  // Anything left that looks like a key or token: 24 or more characters
  // of letters and digits (both), as in base64 or hex.
  (
    RegExp(r'[A-Za-z0-9+/_\-]{24,}={0,2}'),
    (m) {
      final s = m[0]!;
      final mixed =
          s.contains(RegExp('[0-9]')) && s.contains(RegExp('[A-Za-z]'));
      return mixed ? '[redacted]' : s;
    },
  ),
];
