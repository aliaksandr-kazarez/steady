/// A level of the storage resolution pyramid. Coarser levels keep the
/// minimum and maximum reading of each bucket, so peaks survive.
enum Resolution {
  /// Every stored reading.
  full(null),
  fiveMinutes(Duration(minutes: 5)),
  fifteenMinutes(Duration(minutes: 15)),
  oneHour(Duration(hours: 1));

  const Resolution(this.bucket);

  /// Bucket width, or null for [full].
  final Duration? bucket;
}
