import 'dart:ui' show PlatformDispatcher;

import 'package:steady_features/steady_features.dart';

import '../features/report/report_pdf.dart';

/// Lays out glucose reports with the bundled fonts, on the paper size of
/// the phone's region. The fonts load once, on the first report.
ClinicReportRenderer systemReportRenderer() {
  Future<ReportFonts>? fonts;
  return (report, {name}) async => buildReportPdf(
    report,
    fonts: await (fonts ??= ReportFonts.load()),
    name: name,
    format: reportPageFormat(PlatformDispatcher.instance.locale.countryCode),
  );
}
