/// In-memory fakes for every port in `steady_core`, a settable clock and
/// predictable ids. Safe to import from app code that builds the test or
/// demo dependency set; it does not depend on `package:test`.
library;

export 'src/testing/fake_clock.dart';
export 'src/testing/fake_sources.dart';
export 'src/testing/in_memory.dart';
