import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:steady_features/steady_features.dart';

import 'shipped_packages.g.dart';

/// Every license notice bundled with the app, from Flutter's license
/// registry, plus the font embedded in glucose reports. The build fills the
/// registry from every package in the lockfile (test and build tools too)
/// plus the Flutter engine and its libraries; [shippedSoftware] says which
/// of those the app is made of.
Future<List<LicenseNotice>> registryLicenses() async => [
  ...await LicenseRegistry.licenses
      .map<LicenseNotice>(
        (e) => (
          packages: e.packages.toList(),
          text: [
            for (final p in e.paragraphs)
              '${'  ' * (p.indent > 0 ? p.indent : 0)}${p.text}',
          ].join('\n\n'),
        ),
      )
      .toList(),
  (
    packages: [reportFont],
    text: await rootBundle.loadString(reportFontLicense),
  ),
];

/// The font embedded in glucose report PDFs, listed with the packages.
const reportFont = 'Inter';
const reportFontLicense = 'assets/fonts/Inter-OFL.txt';

/// What this platform's build is made of, from the list
/// `tools/shipped_packages` generates from the app's imports.
ShippedSoftware shippedSoftware([TargetPlatform? platform]) => (
  packages: {
    ...switch (platform ?? defaultTargetPlatform) {
      TargetPlatform.android => shippedPackages['android']!,
      TargetPlatform.iOS => shippedPackages['ios']!,
      _ => {for (final p in shippedPackages.values) ...p},
    },
    reportFont,
  },
  resolved: {...resolvedPackages, reportFont},
);
