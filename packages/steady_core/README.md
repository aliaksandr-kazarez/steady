# steady_core

Pure Dart logic for Steady. No Flutter imports are allowed here. Everything
else in the repo codes against the contracts in this package.

| Import | What it gives you |
| --- | --- |
| `package:steady_core/steady_core.dart` | Models, `GlucoseSeries`, ports, setup-flow steps, `Clock`, `IdGenerator`, `Latest` |
| `package:steady_core/testing.dart` | An in-memory fake for every port, `FakeGlucoseSource`, `FakeClock`, `sequentialIds()`. No `package:test`, so the app's demo and test wiring may import it |
| `package:steady_core/contracts.dart` | Behaviour suites on `package:test`: `glucoseSourceContract()` for sources, and `glucoseRepositoryContract()`, `logRepositoryContract()`, `activityRepositoryContract()`, `derivedCacheContract()`, `settingsStoreContract()` for storage. Test files only |

## Rules the contracts fix

- Times are UTC. Models convert a local `DateTime` on construction. Windows
  are half-open: `from <= time < to`.
- Glucose is mg/dL as a double. A stored reading is identified by
  (source, kind, time).
- `GlucoseSeries.resolve` is the one place raw readings become the series
  the app shows: best source per five-minute bucket (Bluetooth, LibreLinkUp,
  Health, demo), then history wins over live within 90 seconds. Live
  readings between history points stay, so a short peak never disappears
  when history catches up. `GlucoseRepository.range` returns a resolved
  series; `raw` returns what is stored.
- Streams that describe a state (`GlucoseSource.status`,
  `SettingsStore.watch`, `LogRepository.watch`, `SourceSetupFlow.steps`)
  emit the current value to every new listener first. `Latest<T>` implements
  that.
- A source's setup is a `SourceSetupFlow`; `HandlerSetupFlow` builds one from
  a single function. Step texts come from the source.
- `DerivedCache` stores JSON maps by kind and key together with the time
  range each value was computed from, so storage does not depend on the
  result types of the metrics and meals modules.
- A log entry stores its UTC time plus the UTC offset it was logged at.

## Changing a contract

Contracts are frozen once merged. A change goes in its own small PR, merged
before the code that needs it, with a note to the open threads.
