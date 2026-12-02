/// Glucose display units. Values are stored internally in mg/dL.
enum GlucoseUnit {
  mgdl('mg/dL'),
  mmol('mmol/L');

  const GlucoseUnit(this.label);
  final String label;

  /// mg/dL per mmol/L for glucose (molar mass 180.16 g/mol).
  static const double mgdlPerMmol = 18.0182;

  double fromMgdl(double mgdl) =>
      this == GlucoseUnit.mgdl ? mgdl : mgdl / mgdlPerMmol;

  /// Formats a mg/dL value in this unit, without the label.
  String format(double mgdl) => this == GlucoseUnit.mgdl
      ? mgdl.round().toString()
      : fromMgdl(mgdl).toStringAsFixed(1);
}
