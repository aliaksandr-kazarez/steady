# source_librelinkup

Glucose shared through a LibreLinkUp follower account, as `LibreLinkUpSource`
(a `GlucoseSource`). Pure Dart over `http.Client`.

- **Sign-in**: email and password in the generic setup screen (password
  field hidden). Follows the region redirect, and shows a step to accept
  updated terms of use or privacy notice when LibreLinkUp asks for it.
- **Storage**: email, password and session token live only in the
  `SecretStore` the app passes in (Keychain / Keystore via
  `SecureSecretStore`), under one key, `source_librelinkup.session`. Nothing
  else holds them: statuses, setup steps and `LluDiagnostics` are built
  without them, and a test checks that.
- **Session**: the token is renewed from each response's ticket; when it
  expires or is refused the source signs in again with the stored
  credentials, once. A changed password ends in an `authFailed` status.
- **Data**: `fetch` reads `/llu/connections/{id}/graph` (about 12 hours of
  history every 5 minutes, plus the current value as a live reading). The
  graph is cached for 30 seconds. `watch` polls about once a minute while
  the app listens (foreground). HTTP 429 or a sign-in lockout pauses
  requests for 5 minutes.
- **Failures**: `network`, `rateLimited`, `authFailed` and `unavailable`
  (server errors, unknown regions, schema drift with the field named).
- **Several people**: an account that follows more than one person shows
  the first; the setup's last step says so.

Not yet: background refresh while the app is closed, and choosing which
followed person to show.

Tests run against `FakeLibreLinkUpServer` (`package:source_librelinkup/testing.dart`)
and recorded-shape responses in `test/fixtures` (made-up ids and values).
The real service is checked by hand on a device.
