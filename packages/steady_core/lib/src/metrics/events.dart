import 'package:meta/meta.dart';

import '../model/target_range.dart';
import '../model/time_range.dart';
import '../series/glucose_series.dart';
import 'json.dart';
import 'thresholds.dart';
import 'weights.dart';

/// Something notable in the glucose curve, found by pure rules over the
/// data. Events carry numbers only; wording lives in the copy layer.
@immutable
sealed class GlucoseEvent {
  const GlucoseEvent(this.span);

  final TimeRange span;

  Map<String, Object?> toJson();

  static GlucoseEvent fromJson(Map<String, Object?> json) =>
      switch (json['type']) {
        'low' => LowEvent.fromJson(json),
        'rise' => RiseEvent.fromJson(json),
        final t => throw FormatException('Unknown event type $t'),
      };
}

/// Glucose under the target range's low limit for at least
/// [MetricThresholds.lowMinDuration] without a break in the data.
final class LowEvent extends GlucoseEvent {
  LowEvent({
    required TimeRange span,
    required this.lowestMgdl,
    required DateTime lowestAt,
    required this.reachedVeryLow,
  }) : lowestAt = lowestAt.toUtc(),
       super(span);

  factory LowEvent.fromJson(Map<String, Object?> json) => LowEvent(
    span: rangeFromJson(json['span']),
    lowestMgdl: doubleFromJson(json['lowest'])!,
    lowestAt: timeFromJson(json['lowestAt']),
    reachedVeryLow: json['veryLow']! as bool,
  );

  final double lowestMgdl;
  final DateTime lowestAt;

  /// Whether it went under the very low limit at some point.
  final bool reachedVeryLow;

  @override
  Map<String, Object?> toJson() => {
    'type': 'low',
    'span': rangeToJson(span),
    'lowest': lowestMgdl,
    'lowestAt': lowestAt.millisecondsSinceEpoch,
    'veryLow': reachedVeryLow,
  };

  @override
  bool operator ==(Object other) =>
      other is LowEvent &&
      other.span == span &&
      other.lowestMgdl == lowestMgdl &&
      other.lowestAt == lowestAt &&
      other.reachedVeryLow == reachedVeryLow;

  @override
  int get hashCode => Object.hash(span, lowestMgdl, lowestAt, reachedVeryLow);

  @override
  String toString() => 'LowEvent($span, lowest $lowestMgdl)';
}

/// A rise of at least [MetricThresholds.riseMinMgdl] over the lowest value
/// of the preceding [MetricThresholds.riseLookback]. The span runs from
/// that lowest reading to the reading where glucose had come back down by
/// [MetricThresholds.riseRecoveryShare] of the rise, or had gone
/// [MetricThresholds.risePlateau] without a new peak, or to the last
/// reading before a gap or the end of the data.
final class RiseEvent extends GlucoseEvent {
  RiseEvent({
    required TimeRange span,
    required this.baselineMgdl,
    required this.peakMgdl,
    required DateTime peakAt,
    required this.isOngoing,
  }) : peakAt = peakAt.toUtc(),
       super(span);

  factory RiseEvent.fromJson(Map<String, Object?> json) => RiseEvent(
    span: rangeFromJson(json['span']),
    baselineMgdl: doubleFromJson(json['baseline'])!,
    peakMgdl: doubleFromJson(json['peak'])!,
    peakAt: timeFromJson(json['peakAt']),
    isOngoing: json['ongoing']! as bool,
  );

  /// The lowest value before the rise; [span] starts at it.
  final double baselineMgdl;
  final double peakMgdl;
  final DateTime peakAt;

  /// True when the data ends before glucose came back down, so the peak
  /// may still grow. A rise cut by a gap in the data is not ongoing.
  final bool isOngoing;

  double get riseMgdl => peakMgdl - baselineMgdl;
  Duration get timeToPeak => peakAt.difference(span.start);

  @override
  Map<String, Object?> toJson() => {
    'type': 'rise',
    'span': rangeToJson(span),
    'baseline': baselineMgdl,
    'peak': peakMgdl,
    'peakAt': peakAt.millisecondsSinceEpoch,
    'ongoing': isOngoing,
  };

  @override
  bool operator ==(Object other) =>
      other is RiseEvent &&
      other.span == span &&
      other.baselineMgdl == baselineMgdl &&
      other.peakMgdl == peakMgdl &&
      other.peakAt == peakAt &&
      other.isOngoing == isOngoing;

  @override
  int get hashCode =>
      Object.hash(span, baselineMgdl, peakMgdl, peakAt, isOngoing);

  @override
  String toString() =>
      'RiseEvent($span, $baselineMgdl -> $peakMgdl'
      '${isOngoing ? ', ongoing' : ''})';
}

/// Lows inside [period], oldest first. A low already under way at the
/// period start is clipped to the period.
List<LowEvent> detectLows(
  GlucoseSeries series,
  TimeRange period, {
  TargetRange range = TargetRange.standard,
}) {
  final minMs = MetricThresholds.lowMinDuration.inMilliseconds;
  final out = <LowEvent>[];
  final run = <WeightedReading>[];
  void flush() {
    if (run.isEmpty) return;
    final ms = run.last.endMs - run.first.startMs;
    if (ms >= minMs) {
      var lowest = run.first;
      for (final w in run) {
        if (w.mgdl < lowest.mgdl) lowest = w;
      }
      out.add(
        LowEvent(
          span: TimeRange(
            DateTime.fromMillisecondsSinceEpoch(run.first.startMs, isUtc: true),
            DateTime.fromMillisecondsSinceEpoch(run.last.endMs, isUtc: true),
          ),
          lowestMgdl: lowest.mgdl,
          lowestAt: lowest.reading.time,
          reachedVeryLow: lowest.mgdl < range.veryLow,
        ),
      );
    }
    run.clear();
  }

  for (final w in weighReadings(series, period)) {
    final contiguous = run.isNotEmpty && run.last.endMs == w.startMs;
    if (!contiguous) flush();
    if (w.mgdl < range.low) {
      run.add(w);
    } else {
      flush();
    }
  }
  flush();
  return out;
}

/// Rises among the readings inside [period], oldest first.
List<RiseEvent> detectRises(GlucoseSeries series, TimeRange period) {
  final readings = series.within(period).readings;
  final lookback = MetricThresholds.riseLookback.inMilliseconds;
  final maxGap = MetricThresholds.eventMaxGap.inMilliseconds;
  final plateau = MetricThresholds.risePlateau.inMilliseconds;
  final out = <RiseEvent>[];

  // Indices of candidate baselines: increasing values, so the first is the
  // lowest reading of the lookback window (the latest one on ties).
  final mins = <int>[];
  var minsHead = 0;
  int? baseline, peak;

  int ms(int i) => readings[i].time.millisecondsSinceEpoch;
  double v(int i) => readings[i].mgdl;
  void restartAt(int i) {
    mins
      ..clear()
      ..add(i);
    minsHead = 0;
  }

  void close(int endIndex, {required bool ongoing}) {
    out.add(
      RiseEvent(
        span: TimeRange(
          readings[baseline!].time,
          readings[endIndex].time.add(const Duration(milliseconds: 1)),
        ),
        baselineMgdl: v(baseline!),
        peakMgdl: v(peak!),
        peakAt: readings[peak!].time,
        isOngoing: ongoing,
      ),
    );
    baseline = peak = null;
  }

  for (var i = 0; i < readings.length; i++) {
    if (i > 0 && ms(i) - ms(i - 1) > maxGap) {
      if (baseline != null) close(i - 1, ongoing: false);
      restartAt(i);
      continue;
    }
    if (baseline == null) {
      while (mins.length > minsHead && v(mins.last) >= v(i)) {
        mins.removeLast();
      }
      mins.add(i);
      while (ms(mins[minsHead]) < ms(i) - lookback) {
        minsHead++;
      }
      final low = mins[minsHead];
      if (v(i) - v(low) >= MetricThresholds.riseMinMgdl) {
        baseline = low;
        peak = i;
      }
    } else if (v(i) > v(peak!)) {
      peak = i;
    } else if (ms(i) - ms(peak!) >= plateau ||
        v(i) <=
            v(peak!) -
                (v(peak!) - v(baseline!)) *
                    MetricThresholds.riseRecoveryShare) {
      close(i, ongoing: false);
      restartAt(i);
    }
  }
  if (baseline != null) close(readings.length - 1, ongoing: true);
  return out;
}
