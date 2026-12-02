/// Injectable time source so logic can be tested deterministically.
///
/// Production code receives [systemClock]; tests pass a fixed or
/// advancing clock instead of calling `DateTime.now()` directly.
typedef Clock = DateTime Function();

DateTime systemClock() => DateTime.now();

/// Midnight at the start of [t]'s local day.
DateTime startOfDay(DateTime t) => DateTime(t.year, t.month, t.day);
