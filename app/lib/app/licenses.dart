import 'package:flutter/foundation.dart';
import 'package:steady_features/steady_features.dart';

/// Every license notice shipped with the app, from Flutter's license
/// registry. The build fills the registry from every package in the
/// lockfile plus the Flutter engine and its libraries, so the open-source
/// page lists exactly what is in the build, with no list kept by hand.
Future<List<LicenseNotice>> registryLicenses() => LicenseRegistry.licenses
    .map<LicenseNotice>(
      (e) => (
        packages: e.packages.toList(),
        text: [
          for (final p in e.paragraphs)
            '${'  ' * (p.indent > 0 ? p.indent : 0)}${p.text}',
        ].join('\n\n'),
      ),
    )
    .toList();
