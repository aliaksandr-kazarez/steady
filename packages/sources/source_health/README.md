# source_health

Glucose, steps, workouts and sleep from Apple Health (HealthKit, iOS) and
Health Connect (Android), as written there by the sensor's own app.

| Class | Port | Notes |
| --- | --- | --- |
| `HealthGlucoseSource` | `GlucoseSource` | Passes `glucoseSourceContract()` on both platforms (with a fake gateway). Not live: the sync fetches on start, resume and its foreground timer |
| `HealthActivitySource` | `ActivitySource` | Hourly step totals (the store merges phone and watch), workouts in minutes, sleep merged into blocks across writers |
| `HealthStepsSource` | `StepsSource` | Hourly step totals for the steps import; asks for steps only, so it works with any glucose source |
| `HealthWorkoutSource` | `WorkoutSource` | Finished workouts with their type (run, walk, cycle, swim, strength, yoga, other) for the workout import; asks for workouts only, so it works with any glucose source |
| `PluginHealthGateway` | `HealthGateway` | The only code that touches `package:health`; copies data points into plain records and errors into `SourceException` |
| `FakeHealthGateway` | `HealthGateway` | `package:source_health/testing.dart`, for tests and headless e2e |

## Wiring (in `app/lib/app/`)

```dart
final gateway = PluginHealthGateway();
final health = HealthGlucoseSource(
  gateway: gateway,
  clock: systemClock,
  store: secretStore, // remembers that setup finished
);
await health.restore(); // no permission sheet; connected if set up before
final activity = HealthActivitySource(gateway: gateway);
// health.diagnostics streams HealthDiagnostics for the diagnostics screen.
```

Connecting asks for glucose only. Steps, workouts and sleep each have a
switch in Settings > Data sources that asks for that kind of data when
turned on, so the app never asks for data it does not show.

## Mapping rules

- Every reading is `ReadingKind.history` with source `health`, mg/dL, UTC.
- mmol/L is converted; values are rounded to 0.1 mg/dL so Health Connect's
  mmol/L round trip leaves no float noise.
- Values outside 10 to 1000 mg/dL are dropped (nearly always an mmol/L
  number stored as mg/dL).
- Typed-in values (fingersticks) stay out of the curve unless
  `includeUserEntered` is set.
- Two samples at the same time (two apps, or one app writing twice): the
  writer id, then sample id, that sorts first wins, so any window gives the
  same answer.
- Every fetch records a `GlucoseMappingReport` (received, kept, dropped by
  reason, writing apps) in `HealthDiagnostics`.

## Status

- `needsSetup` until the setup flow finishes; the finish is remembered in
  the `SecretStore` under `source_health.connected`, because HealthKit never
  tells an app whether read access was granted.
- `stale` when a fetch that reaches "now" has seen nothing newer than
  30 minutes. Sensor apps often write to Apple Health in batches or with a
  delay, so stale is common with this source; the diagnostics screen shows
  the newest reading's time.
- `error(permissionDenied)` when Health Connect reports read access off;
  `error(unavailable)` when Health Connect is missing.

## Platform setup (done in `app/`)

- iOS: HealthKit entitlement (`Runner/Runner.entitlements`),
  `NSHealthShareUsageDescription`, and `NSHealthUpdateUsageDescription`
  for saving glucose (Settings > Data sources > Save to Apple Health).
- Android: `FlutterFragmentActivity`, compileSdk 37, minSdk 26,
  `READ_BLOOD_GLUCOSE`, `WRITE_BLOOD_GLUCOSE`, `READ_STEPS`, `READ_EXERCISE`, `READ_SLEEP`, the
  Health Connect `<queries>` entries, the permission-rationale intent filter
  and the `ViewPermissionUsageActivity` alias.

Not yet: HealthKit background delivery (needs a native observer query and
the background-delivery entitlement; the plugin has neither), and Health
Connect history beyond 30 days (`READ_HEALTH_DATA_HISTORY`).

