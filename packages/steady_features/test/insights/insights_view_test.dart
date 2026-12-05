import 'package:steady_core/steady_core.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

import 'fixtures.dart';

InsightsView compute(
  GlucoseSeries series, {
  InsightsPeriod period = InsightsPeriod.twoWeeks,
  AppSettings settings = const AppSettings(),
  bool use24h = true,
}) => InsightsView.compute(
  series: series,
  period: period,
  now: now,
  settings: settings,
  use24h: use24h,
);

/// Every string a view shows, for the wording scan.
List<String> strings(InsightsView v) => [
  v.timeInRangeValue,
  v.rangeCaption,
  ?v.rangeGoal,
  v.timeInRangeSemantics,
  ...v.legend,
  for (final m in v.metrics) ...[m.label, m.value],
  ?v.earlyEstimate,
  v.agpSemantics,
  ?v.overnight,
  for (final p in v.patterns) ...[p.title, p.body],
  v.basis,
  v.footer,
  for (final m in InsightsMetric.values) ...[v.info(m).title, v.info(m).body],
];

void main() {
  group('the target range setting', () {
    // Half the time at 100, half at 160 mg/dL.
    final series = days(14, value: (t) => t.hour < 12 ? 100 : 160);

    test('standard counts 160 in range and shows the consensus goal', () {
      final v = compute(series);
      expect(v.timeInRangeValue, '100');
      expect(v.rangeGoal, 'Published goal for this range: over 70%');
    });

    test('tight counts 160 above range and has no goal', () {
      final v = compute(
        series,
        settings: AppSettings(
          targetRange: RangePreset.tight.range!,
          rangePreset: RangePreset.tight,
        ),
      );
      expect(v.timeInRangeValue, '50');
      expect(v.rangeCaption, 'in range 70 to 140 mg/dL');
      expect(v.legend, contains('High 50%'));
      expect(v.agpBandLabels, ('70', '140'));
      expect(v.rangeGoal, isNull);
    });

    test('older adults shows its own goal', () {
      final v = compute(
        series,
        settings: const AppSettings(rangePreset: RangePreset.olderOrHighRisk),
      );
      expect(v.rangeGoal, 'Published goal for this range: over 50%');
    });

    test('a custom very high line moves the very high share', () {
      final v = compute(
        days(14, value: (t) => t.hour < 12 ? 100 : 230),
        settings: const AppSettings(
          targetRange: TargetRange(veryHigh: 220),
          rangePreset: RangePreset.custom,
        ),
      );
      expect(v.legend, contains('Very high 50%'));
    });
  });

  group('two steady weeks at 100 mg/dL', () {
    final v = compute(days(14));

    test('time in range and legend', () {
      expect(v.hasData, isTrue);
      expect(v.timeInRangeValue, '100');
      expect(v.rangeCaption, 'in range 70 to 180 mg/dL');
      expect(v.timeInRangeSemantics, '100% in range, 70 to 180 mg/dL');
      expect(v.legend, ['Very low 0%', 'Low 0%', 'High 0%', 'Very high 0%']);
      expect(v.timeInRange.inRange, 1);
    });

    test('metric strip', () {
      expect(v.metrics.map((m) => m.toString()), [
        'Average: 100',
        'GMI: 5.7%',
        'Variability: 0%',
        'Sensor data: 100%',
      ]);
    });

    test('a full 14 days is not an early estimate', () {
      expect(v.earlyEstimate, isNull);
    });

    test('typical day has a bucket for every 15 minutes', () {
      expect(v.agp, hasLength(96));
      expect(v.hasAgp, isTrue);
      expect(v.agp.every((b) => b.p50 == 100), isTrue);
      expect(v.agpTimeLabels, ['00:00', '12:00', '24:00']);
      expect(v.agpBandLabels, ('70', '180'));
    });

    test('overnight combines the nights of the period', () {
      expect(
        v.overnight,
        'From 00:00 to 06:00, over 14 nights: time in range 100%, average '
        'glucose 100 mg/dL. Nights with time below 70 mg/dL for 15 min or '
        'longer: 0.',
      );
    });

    test('imported sleep adds the glucose while asleep', () {
      final nights = [
        for (var d = 1; d <= 3; d++)
          ActivitySample(
            start: DateTime(now.year, now.month, now.day - d, 23),
            end: DateTime(now.year, now.month, now.day - d + 1, 6),
            kind: ActivitySampleKind.sleep,
            value: 400,
          ),
      ];
      final withSleep = InsightsView.compute(
        series: days(14),
        period: InsightsPeriod.twoWeeks,
        now: now,
        samples: nights,
      );
      expect(
        withSleep.overnight,
        endsWith(
          'Sleep data for 3 nights, 6 h 40 min asleep on average. While '
          'asleep: time in range 100%, average glucose 100 mg/dL.',
        ),
      );
    });

    test('a night written as many short stages counts as one night', () {
      final stages = [
        for (var d = 1; d <= 2; d++) ...[
          ActivitySample(
            start: DateTime(now.year, now.month, now.day - d, 23),
            end: DateTime(now.year, now.month, now.day - d + 1, 2),
            kind: ActivitySampleKind.sleep,
            value: 180,
          ),
          ActivitySample(
            start: DateTime(now.year, now.month, now.day - d + 1, 2, 10),
            end: DateTime(now.year, now.month, now.day - d + 1, 6, 10),
            kind: ActivitySampleKind.sleep,
            value: 240,
          ),
        ],
      ];
      final v = InsightsView.compute(
        series: days(14),
        period: InsightsPeriod.twoWeeks,
        now: now,
        samples: stages,
      );
      expect(v.overnight, contains('Sleep data for 2 nights, 7 h asleep'));
    });

    test('basis and footer', () {
      expect(v.basis, 'Based on sensor data from the last 14 days.');
      expect(v.footer, Templates.footer);
    });
  });

  group('early estimate', () {
    test('a 7-day period is always an early estimate', () {
      final v = compute(days(14), period: InsightsPeriod.week);
      expect(v.earlyEstimate, InsightCopy().earlyEstimate);
      expect(v.earlyEstimate, startsWith('Early estimate'));
    });

    test('14 days with 5 days of data is an early estimate', () {
      final v = compute(days(5));
      expect(v.metrics.last.value, '36');
      expect(v.earlyEstimate, isNotNull);
    });

    test('90 days with 14 days of data is an early estimate', () {
      final v = compute(days(14), period: InsightsPeriod.quarter);
      expect(v.earlyEstimate, isNotNull);
      expect(v.basis, 'Based on sensor data from the last 90 days.');
    });

    test('30 full days is not', () {
      expect(
        compute(days(30), period: InsightsPeriod.month).earlyEstimate,
        isNull,
      );
    });
  });

  test('no readings: dashes, no estimate, no patterns', () {
    final v = compute(GlucoseSeries.empty);
    expect(v.hasData, isFalse);
    expect(v.timeInRangeValue, '–');
    expect(v.legend, everyElement(endsWith('–')));
    expect(v.metrics.map((m) => m.value), ['–', '–', '–', '0']);
    expect(v.earlyEstimate, isNull);
    expect(v.hasAgp, isFalse);
    expect(v.overnight, isNull);
    expect(v.patterns, isEmpty);
    expect(v.basis, 'No sensor readings in the last 14 days.');
  });

  test('half high, half in range', () {
    // Alternating hours: even hours at 200, odd at 100.
    final v = compute(days(14, value: (t) => t.hour.isEven ? 200 : 100));
    expect(v.timeInRangeValue, '50');
    expect(v.legend, ['Very low 0%', 'Low 0%', 'High 50%', 'Very high 0%']);
    expect(v.metrics.first.value, '150');
  });

  test('lows at night are counted per night', () {
    // 02:00 to 02:30 at 60 mg/dL on every night.
    final v = compute(
      days(14, value: (t) => t.hour == 2 && t.minute < 30 ? 60 : 110),
    );
    expect(v.overnight, contains('for 15 min or longer: 14.'));
    expect(v.legend[1], isNot('Low 0%'));
  });

  test('mmol/L and a 12-hour clock', () {
    final v = compute(
      days(14),
      settings: const AppSettings(unit: GlucoseUnit.mmol),
      use24h: false,
    );
    expect(v.rangeCaption, 'in range 3.9 to 10.0 mmol/L');
    expect(v.metrics.first.value, '5.5');
    expect(v.agpBandLabels, ('3.9', '10.0'));
    expect(v.agpTimeLabels, ['12:00 AM', '12:00 PM', '12:00 AM']);
    expect(v.overnight, contains('From 12:00 AM to 6:00 AM'));
    expect(v.info(InsightsMetric.timeInRange).body, contains('3.9 mmol/L'));
  });

  test('a custom target range moves the bands', () {
    final v = compute(
      days(14, value: (_) => 150),
      settings: const AppSettings(targetRange: TargetRange(low: 70, high: 140)),
    );
    expect(v.timeInRangeValue, '0');
    expect(v.rangeCaption, 'in range 70 to 140 mg/dL');
  });

  test('a time of day with less time in range shows as a pattern', () {
    final v = compute(days(15, value: (t) => t.hour >= 18 ? 230 : 110));
    expect(v.patterns.map((p) => p.title), contains(Templates.dayPartTitle));
  });

  test('every "What is this?" sheet has a title and body', () {
    for (final m in InsightsMetric.values) {
      final info = metricInfo(m);
      expect(info.title, isNotEmpty);
      expect(info.body, isNotEmpty);
    }
    expect(
      metricInfo(InsightsMetric.gmi).body,
      contains('The formula: 3.31 + 0.02392 x'),
    );
    // Plain meaning first, the term after it.
    final cv = metricInfo(InsightsMetric.variability).body;
    expect(cv, startsWith('How much your readings moved'));
    expect(cv, contains('coefficient of variation (CV)'));
    expect(metricInfo(InsightsMetric.gmi).body, contains('not a lab test'));
  });

  test('nothing the screen says breaks the wording rules', () {
    for (final v in [
      compute(days(15, value: (t) => t.hour >= 18 ? 230 : 110)),
      compute(GlucoseSeries.empty, period: InsightsPeriod.week),
      compute(
        days(5, value: (t) => t.hour == 2 ? 50 : 120),
        settings: const AppSettings(unit: GlucoseUnit.mmol),
        use24h: false,
      ),
    ]) {
      for (final s in strings(v)) {
        expect(findForbiddenWording(s), isEmpty, reason: s);
      }
    }
  });

  test('same inputs give an equal view', () {
    expect(compute(days(14)), compute(days(14)));
    expect(
      compute(days(14)),
      isNot(compute(days(14), period: InsightsPeriod.week)),
    );
  });
}
