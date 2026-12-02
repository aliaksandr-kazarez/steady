import 'package:steady_core/steady_core.dart';

import 'health_gateway.dart';

/// The words of the Health setup flow. Plain facts and where to find a
/// setting; no health advice.
final class HealthSetupTexts {
  const HealthSetupTexts(this.platform);

  final HealthPlatform platform;

  bool get _ios => platform == HealthPlatform.appleHealth;
  String get _name => platform.label;

  String get _settingsPath => _ios
      ? 'Settings > Health > Data Access & Devices > Steady'
      : 'Health Connect > App permissions > Steady';

  String get failureTitle => 'Could not connect to $_name';

  SetupPermission get permission => SetupPermission(
    title: 'Read glucose from $_name',
    body:
        'Your sensor app can save glucose readings to $_name. Steady reads '
        'them, along with steps, workouts and sleep if you allow it, to '
        'show them next to your day. Steady doesn’t save anything to '
        '$_name while it reads glucose from there, and nothing leaves your '
        'phone.',
    actionLabel: 'Continue',
  );

  SetupSearching get connecting =>
      SetupSearching(title: 'Connecting to $_name');

  SetupFailed unavailable(HealthAvailability availability) =>
      switch (availability) {
        HealthAvailability.notInstalled => const SetupFailed(
          title: 'Health Connect is not installed',
          body:
              'Install Health Connect from Google Play, then come back and '
              'try again.',
          kind: SourceErrorKind.unavailable,
        ),
        HealthAvailability.updateRequired => const SetupFailed(
          title: 'Health Connect needs an update',
          body:
              'Update Health Connect from Google Play, then come back and '
              'try again.',
          kind: SourceErrorKind.unavailable,
        ),
        _ => SetupFailed(
          title: '$_name is not available on this device',
          kind: SourceErrorKind.unavailable,
          canRetry: false,
        ),
      };

  SetupFailed get denied => SetupFailed(
    title: 'Steady cannot read glucose yet',
    body:
        'Turn on Blood Glucose for Steady in $_settingsPath, then try '
        'again.',
    kind: SourceErrorKind.permissionDenied,
  );

  SetupDone done(int readingsLastDay) => SetupDone(
    title: 'Connected to $_name',
    body: readingsLastDay > 0
        ? 'Found $readingsLastDay glucose readings from the last 24 hours.'
        : 'No glucose readings from the last 24 hours yet. Check that your '
              'sensor app saves glucose to $_name'
              '${_ios ? ', and that Blood Glucose is on for Steady in $_settingsPath' : ''}.',
  );
}
