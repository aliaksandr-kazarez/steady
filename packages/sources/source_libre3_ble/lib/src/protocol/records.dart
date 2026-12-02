import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'bytes.dart';

/// A 16-bit glucose word: bits 0-12 the value in mg/dL, bits 13-14 a status,
/// bit 15 set when the value must not be shown.
@immutable
final class PackedGlucose {
  const PackedGlucose(this.raw);

  final int raw;

  int get value => raw & 0x1fff;
  int get status => (raw >> 13) & 0x3;
  bool get qualityError => raw & 0x8000 != 0;

  /// The value as the official apps would show it, or null when it cannot
  /// be shown. Out-of-range values are pinned to the ends of the display
  /// range (39 and 501 mg/dL), as the sensor's own apps do.
  double? get displayMgdl {
    if (qualityError) return null;
    if (value >= 1 && value <= 38) return 39;
    if (value >= 39 && value <= 501) return value.toDouble();
    if (value >= 502 && value <= 999) return 501;
    return null;
  }
}

/// The decrypted `glucoseData` notification, sent once a minute (29 bytes).
@immutable
final class RealtimeGlucose {
  const RealtimeGlucose({
    required this.lifeCount,
    required this.current,
    required this.rateOfChange,
    required this.historicalLifeCount,
    required this.historical,
    required this.trendRaw,
    required this.actionable,
  });

  factory RealtimeGlucose.parse(List<int> p) {
    if (p.length != 29) {
      throw FormatException('glucoseData is ${p.length} bytes, expected 29');
    }
    return RealtimeGlucose(
      lifeCount: u16le(p, 0),
      current: PackedGlucose(u16le(p, 2)),
      rateOfChange: i16le(p, 4) / 100,
      historicalLifeCount: u16le(p, 10),
      historical: PackedGlucose(u16le(p, 12)),
      trendRaw: p[14] & 0x07,
      actionable: p[14] & 0x08 != 0,
    );
  }

  /// Minutes since the sensor was started.
  final int lifeCount;
  final PackedGlucose current;

  /// mg/dL per minute.
  final double rateOfChange;

  /// The minute of the newest 5-minute history record, which the sensor
  /// repeats in every realtime frame.
  final int historicalLifeCount;
  final PackedGlucose historical;
  final int trendRaw;
  final bool actionable;

  /// The sensor's own arrow, or null when it has not determined one.
  Trend? get trend => switch (trendRaw) {
    1 => Trend.fallingFast,
    2 => Trend.falling,
    3 => Trend.flat,
    4 => Trend.rising,
    5 => Trend.risingFast,
    _ => null,
  };

  /// The current value, or null when the sensor marks it as not showable
  /// (quality error or a sensor condition other than OK).
  double? get currentMgdl => current.status == 0 ? current.displayMgdl : null;
}

/// The decrypted `patchStatus` notification (12 bytes).
@immutable
final class PatchStatus {
  const PatchStatus({
    required this.errorData,
    required this.patchState,
    required this.currentLifeCount,
  });

  factory PatchStatus.parse(List<int> p) {
    if (p.length != 12) {
      throw FormatException('patchStatus is ${p.length} bytes, expected 12');
    }
    return PatchStatus(
      errorData: u16le(p, 2),
      patchState: p[7],
      currentLifeCount: u16le(p, 8),
    );
  }

  /// 0 none, 3 failed to start, 5 expired, 6 and 8 shut down, 7 replace.
  final int errorData;

  /// 4 is active.
  final int patchState;

  /// Minutes since the sensor was started.
  final int currentLifeCount;

  /// The sensor has finished or failed and will give no more readings.
  bool get ended =>
      const {3, 5, 6, 7, 8}.contains(errorData) ||
      (errorData == 0 && const {3, 5, 6, 7, 8}.contains(patchState));
}

/// A decrypted `historicData` page: six 5-minute records (14 bytes).
@immutable
final class HistoricalPage {
  const HistoricalPage({required this.startLifeCount, required this.values});

  factory HistoricalPage.parse(List<int> p) {
    if (p.length != 14) {
      throw FormatException('historicData is ${p.length} bytes, expected 14');
    }
    return HistoricalPage(
      startLifeCount: u16le(p, 0),
      values: [for (var i = 0; i < 6; i++) PackedGlucose(u16le(p, 2 + i * 2))],
    );
  }

  final int startLifeCount;
  final List<PackedGlucose> values;

  /// The minute of record [i].
  int lifeCountAt(int i) => startLifeCount + i * 5;
}

/// Plaintext of the 7-byte patch-control command that asks for history
/// records at or after [lifeCount]. It is sent encrypted like any other
/// data-plane frame.
Uint8List historicalBackfillCommand(int lifeCount, {int selector = 0}) =>
    Uint8List.fromList([
      0x01,
      0x00,
      selector,
      lifeCount & 0xff,
      (lifeCount >> 8) & 0xff,
      0x00,
      0x00,
    ]);
