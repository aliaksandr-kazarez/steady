import 'package:steady_core/steady_core.dart';
import 'package:test/test.dart';

void main() {
  HandlerSetupFlow loginFlow() => HandlerSetupFlow(
    initial: const SetupInfo(title: 'About this source'),
    onInput: (current, input, emit) async {
      switch ((current, input)) {
        case (SetupInfo(), SetupContinue()):
        case (SetupFailed(), SetupRetry()):
          return const SetupCredentials(
            title: 'Sign in',
            fields: [
              SetupField(key: 'email', label: 'Email'),
              SetupField(
                key: 'password',
                label: 'Password',
                kind: SetupFieldKind.password,
              ),
            ],
          );
        case (SetupCredentials(), SetupFieldsInput(:final values)):
          emit(const SetupSearching(title: 'Signing in'));
          await Future<void>.delayed(Duration.zero);
          if (values['password'] == 'offline') {
            throw const SourceException(SourceErrorKind.network, 'No network');
          }
          if (values['password'] != 'secret') throw StateError('boom');
          return const SetupDone(title: 'Connected');
        default:
          throw StateError('Unexpected $input at $current');
      }
    },
  );

  test(
    'walks the steps and replays the current one to new listeners',
    () async {
      final flow = loginFlow();
      final seen = <SetupStep>[];
      final sub = flow.steps.listen(seen.add);
      await flow.submit(const SetupContinue());
      expect(flow.current, isA<SetupCredentials>());
      expect(await flow.steps.first, same(flow.current));
      await flow.submit(const SetupFieldsInput({'password': 'secret'}));
      await pumpEventQueue();
      expect(seen.map((s) => s.runtimeType), [
        SetupInfo,
        SetupCredentials,
        SetupSearching,
        SetupDone,
      ]);
      expect(() => flow.submit(const SetupContinue()), throwsStateError);
      await sub.cancel();
    },
  );

  test('failures become a failed step that can be retried', () async {
    final flow = loginFlow();
    await flow.submit(const SetupContinue());
    await flow.submit(const SetupFieldsInput({'password': 'offline'}));
    final failed = flow.current as SetupFailed;
    expect(failed.kind, SourceErrorKind.network);
    expect(failed.body, 'No network');
    await flow.submit(const SetupRetry());
    expect(flow.current, isA<SetupCredentials>());
    await flow.submit(const SetupFieldsInput({'password': 'wrong'}));
    expect((flow.current as SetupFailed).kind, SourceErrorKind.unknown);
  });

  test(
    'cancel closes the stream, runs onCancel once and blocks input',
    () async {
      var cancels = 0;
      final flow = HandlerSetupFlow(
        initial: const SetupInfo(title: 'Hello'),
        onInput: (current, input, emit) => const SetupDone(title: 'Done'),
        onCancel: () => cancels++,
      );
      final done = flow.steps.toList();
      await flow.cancel();
      await flow.cancel();
      expect(await done, hasLength(1));
      expect(cancels, 1);
      expect(() => flow.submit(const SetupContinue()), throwsStateError);
    },
  );

  test(
    'Latest replays, dedupes equal values and serves many listeners',
    () async {
      final latest = Latest(1);
      final a = <int>[], b = <int>[];
      final subA = latest.stream.listen(a.add);
      latest.value = 2;
      latest.value = 2;
      final subB = latest.stream.listen(b.add);
      latest.value = 3;
      await pumpEventQueue();
      expect(a, [1, 2, 3]);
      expect(b, [2, 3]);
      await subA.cancel();
      await subB.cancel();
      await latest.close();
    },
  );
}
