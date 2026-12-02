/// A clock tests can set and advance. Pass the instance wherever a `Clock`
/// is expected: `TodayCubit(clock: fakeClock.call)`.
final class FakeClock {
  FakeClock(DateTime start) : _now = start;

  DateTime _now;

  DateTime get now => _now;

  DateTime call() => _now;

  void advance(Duration by) => _now = _now.add(by);

  void set(DateTime to) => _now = to;
}

/// Ids `id-1`, `id-2`, ... for tests. Pass `sequentialIds().call`-style
/// closures wherever an `IdGenerator` is expected.
String Function() sequentialIds({String prefix = 'id-'}) {
  var n = 0;
  return () => '$prefix${++n}';
}
