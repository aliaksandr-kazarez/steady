@Tags(['benchmark'])
library;

import 'package:steady_core/steady_core.dart';
import 'package:steady_data/steady_data.dart';
import 'package:test/test.dart';

/// One year of one-minute readings: about 525,000 rows. Budgets are loose
/// so CI stays stable; the printed numbers are the real result.
void main() {
  test('one year: insert and range queries', () async {
    final storage = await SteadyStorage.inMemory();
    final start = DateTime.utc(2025, 1, 1);
    const minutes = 365 * 24 * 60;
    final readings = [
      for (var m = 0; m < minutes; m++)
        GlucoseReading(
          time: start.add(Duration(minutes: m)),
          mgdl: 100 + (m % 97).toDouble(),
          source: SourceId.libre3Ble,
        ),
    ];

    final insert = Stopwatch()..start();
    for (var i = 0; i < readings.length; i += 7 * 24 * 60) {
      final end = i + 7 * 24 * 60;
      await storage.glucose.upsert(
        readings.sublist(i, end < readings.length ? end : readings.length),
      );
    }
    insert.stop();

    final dayEnd = start.add(const Duration(days: 200));
    final day = Stopwatch()..start();
    final oneDay = await storage.glucose.range(
      dayEnd.subtract(const Duration(days: 1)),
      dayEnd,
    );
    day.stop();

    final cold = Stopwatch()..start();
    final ninety = await storage.glucose.range(
      dayEnd.subtract(const Duration(days: 90)),
      dayEnd,
      resolution: Resolution.oneHour,
    );
    cold.stop();
    final warm = Stopwatch()..start();
    await storage.glucose.range(
      dayEnd.subtract(const Duration(days: 90)),
      dayEnd,
      resolution: Resolution.oneHour,
    );
    warm.stop();

    // ignore: avoid_print
    print(
      'insert ${readings.length} rows: ${insert.elapsedMilliseconds} ms; '
      '1-day full: ${day.elapsedMilliseconds} ms; '
      '90-day hourly cold: ${cold.elapsedMilliseconds} ms, '
      'warm: ${warm.elapsedMilliseconds} ms',
    );
    expect(oneDay.length, 24 * 60);
    expect(ninety.length, 90 * 24 * 2);
    expect(insert.elapsed, lessThan(const Duration(seconds: 60)));
    expect(day.elapsed, lessThan(const Duration(milliseconds: 500)));
    expect(warm.elapsed, lessThan(const Duration(milliseconds: 200)));
    await storage.close();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
