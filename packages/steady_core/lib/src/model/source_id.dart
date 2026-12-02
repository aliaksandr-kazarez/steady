import 'package:meta/meta.dart';

/// Identifies a glucose or activity source, for example Apple Health.
///
/// The [value] is stored with every reading, so it must never change once a
/// source has shipped.
@immutable
final class SourceId implements Comparable<SourceId> {
  const SourceId(this.value);

  final String value;

  static const demo = SourceId('demo');
  static const health = SourceId('health');
  static const libreLinkUp = SourceId('librelinkup');
  static const libre3Ble = SourceId('libre3_ble');

  /// Which source wins when two cover the same five-minute bucket, best
  /// first. Sources not listed rank after these, ordered by [value].
  static const defaultPriority = <SourceId>[
    libre3Ble,
    libreLinkUp,
    health,
    demo,
  ];

  @override
  int compareTo(SourceId other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) => other is SourceId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
