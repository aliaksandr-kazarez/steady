import 'package:steady_core/steady_core.dart';

/// Turns numbers into the strings the app shows, in the person's glucose
/// unit and clock style. Values come in as mg/dL and UTC times, as the
/// logic holds them; times are shown in the device's local zone.
final class Formats {
  const Formats({this.unit = GlucoseUnit.mgdl, this.use24h = true});

  final GlucoseUnit unit;

  /// 24-hour clock ("14:40") or 12-hour ("2:40 PM").
  final bool use24h;

  /// "142" or "7.9": the bare value.
  String value(double mgdl) => unit.format(mgdl);

  /// "142 mg/dL" or "7.9 mmol/L".
  String glucose(double mgdl) => '${unit.format(mgdl)} ${unit.label}';

  /// The size of a change, without a sign: "62 mg/dL" or "3.4 mmol/L".
  String change(double mgdl) => glucose(mgdl.abs());

  /// "40 to 62 mg/dL".
  String span(double fromMgdl, double toMgdl) =>
      '${unit.format(fromMgdl)} to ${glucose(toMgdl)}';

  /// "72%" from 0.72.
  String percent(double fraction) => '${(fraction * 100).round()}%';

  /// "6.8%" for GMI and CV figures already in percent.
  String percentValue(double percent) => '${percent.toStringAsFixed(1)}%';

  /// "14:40" or "2:40 PM", local.
  String time(DateTime t) {
    final l = t.toLocal();
    return hourMinute(l.hour, l.minute);
  }

  /// A clock time from an hour (0 to 24) and minute: "18:00" or "6:00 PM".
  String hourMinute(int hour, [int minute = 0]) {
    final mm = minute.toString().padLeft(2, '0');
    if (use24h) return '${hour.toString().padLeft(2, '0')}:$mm';
    final h = hour % 12 == 0 ? 12 : hour % 12;
    return '$h:$mm ${hour % 24 < 12 ? 'AM' : 'PM'}';
  }

  /// "45 min", "2 h" or "1 h 25 min", to the nearest minute.
  String duration(Duration d) {
    final minutes = (d.inSeconds / 60).round();
    final h = minutes ~/ 60, m = minutes % 60;
    if (h == 0) return '$m min';
    return m == 0 ? '$h h' : '$h h $m min';
  }

  /// "1 meal", "3 meals".
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Local day and month, e.g. "23 Nov".
  String dayMonth(DateTime t) {
    final l = t.toLocal();
    return '${l.day} ${_months[l.month - 1]}';
  }

  /// Local date with the year, e.g. "23 Nov 2026".
  String date(DateTime t) => '${dayMonth(t)} ${t.toLocal().year}';

  String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
}
