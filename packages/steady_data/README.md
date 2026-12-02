# steady_data

Persistence for Steady: SQLite (through Drift, on a background isolate)
implementations of the storage ports in `steady_core`. Pure Dart, no
Flutter. Every repository passes the same behaviour suites as the
in-memory fakes (`package:steady_core/contracts.dart`).

## Use

```dart
final storage = await SteadyStorage.open(
  Directory('${appSupportDir.path}/db'),   // a directory of its own
  excludeFromBackup: platformExcludeFromBackup, // supplied by app/lib/app
);
storage.glucose;    // GlucoseRepository
storage.logs;       // LogRepository
storage.activity;   // ActivityRepository
storage.derived;    // DerivedCache
storage.settings;   // SettingsStore
storage.syncState;  // SyncStateStore
await storage.close();
```

`SteadyStorage.inMemory()` gives a fresh, empty store for tests and the
demo build. Secrets do not live here: `SecretStore` is Keychain/Keystore.

Keeping it in sync is `GlucoseSync` and `DerivedUpdater` in
`package:steady_core` (`lib/src/sync`), which code only against the ports.

## Schema

Plain SQL in `SteadyDatabase.migrations`, no code generation. Times are
microseconds since the epoch (UTC), durations microseconds, so values read
back exactly equal.

| Table | Key | Notes |
| --- | --- | --- |
| `readings` | (source, kind, time) | mg/dL real, trend name; index on time |
| `log_entries` | id | meals, activities and notes in one table, `type` says which; photos are files, the row holds the path |
| `activity_samples` | (kind, start) | from Health |
| `derived_cache` | (kind, key) | JSON value plus the range it covers; safe to drop |
| `sync_state` | source | cursor, last success, last error |
| `settings` | key | one JSON row; missing fields fall back to defaults |
| `reading_levels` | (level, UTC day) | resolution pyramid cache, see below |

Migrations: step `i` takes version `i` to `i + 1`, and a new database runs
every step, so fresh and upgraded installs end up identical. Never edit a
shipped step; append one, and add a test that opens the previous version
(see `test/storage_test.dart`).

## Resolution pyramid

`range(resolution: fiveMinutes | fifteenMinutes | oneHour)` keeps the low
and the high of each bucket. Per UTC day and level the resolved, resampled
points are cached in `reading_levels`; an upsert that changes a reading
drops the levels of the days within five minutes of it. Partial days at
the window edges are computed from raw rows. Results equal resolving
everything and resampling the window (tested against the in-memory fake).

One year of one-minute data (`test/benchmark_test.dart`, Linux CI-class
machine): insert 525,600 rows in about 1.8 s, a one-day full-resolution
range in about 30 ms, a 90-day hourly range in about 420 ms cold and 30 ms
warm.

## Backup exclusion

The app passes `excludeFromBackup`, applied to the database directory
before it opens: `NSURLIsExcludedFromBackupKey` on iOS. On Android the
directory is excluded in the backup rules of the manifest
(`android:fullBackupContent` / `android:dataExtractionRules`).
