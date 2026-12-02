import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';

/// A fake source whose setup flow the test supplies, for setup screen
/// states the demo source never reaches (credentials, failure, warning).
final class ScriptedSource implements GlucoseSource {
  ScriptedSource(this._flow, {SourceId id = const SourceId('scripted')})
    : _fake = FakeGlucoseSource(
        id: id,
        status: const SourceStatus.needsSetup(),
      );

  final SourceSetupFlow Function() _flow;
  final FakeGlucoseSource _fake;

  @override
  SourceId get id => _fake.id;
  @override
  SourceCapabilities get capabilities => _fake.capabilities;
  @override
  Stream<SourceStatus> get status => _fake.status;
  @override
  SourceSetupFlow createSetupFlow() => _flow();
  @override
  Future<List<GlucoseReading>> fetch(DateTime from, DateTime to) =>
      _fake.fetch(from, to);
  @override
  Stream<List<GlucoseReading>> watch() => _fake.watch();
  @override
  Future<void> disconnect() => _fake.disconnect();

  void setStatus(SourceStatus s) => _fake.setStatus(s);
}

/// A LibreLinkUp-like flow: sign in, fail once, then done.
SourceSetupFlow signInFlow() {
  var tries = 0;
  return HandlerSetupFlow(
    initial: const SetupCredentials(
      title: 'Sign in to LibreLinkUp',
      body: 'Use the account the sensor app shares with.',
      fields: [
        SetupField(key: 'email', label: 'Email', kind: SetupFieldKind.email),
        SetupField(
          key: 'password',
          label: 'Password',
          kind: SetupFieldKind.password,
        ),
      ],
    ),
    onInput: (current, input, emit) {
      if (current is SetupFailed) return signInStep;
      if (tries++ == 0) {
        throw const SourceException(
          SourceErrorKind.authFailed,
          'The email or password was not accepted.',
        );
      }
      return const SetupDone(title: 'Connected');
    },
    failureTitle: 'Could not sign in',
  );
}

const signInStep = SetupCredentials(
  title: 'Sign in to LibreLinkUp',
  fields: [SetupField(key: 'email', label: 'Email')],
  errorText: 'Check the email and password.',
);
