import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

const _flag = FeatureFlag(
  key: 'x',
  title: 'X',
  description: 'Offer X',
  testDefault: true,
  storeDefault: false,
);

const _notBuilt = FeatureFlag(
  key: 'gone',
  title: 'Gone',
  description: 'Gone.',
  testDefault: true,
  storeDefault: false,
  builtIn: false,
);

Future<FeatureFlagsView> _loaded(FeatureFlagsCubit cubit) async {
  if (cubit.state.loaded) return cubit.state;
  return cubit.stream.firstWhere((v) => v.loaded);
}

void main() {
  late KeyValueFeatureFlagStore store;
  setUp(() => store = KeyValueFeatureFlagStore(InMemorySecretStore()));

  FeatureFlagsCubit cubit({BuildProfile profile = BuildProfile.test}) =>
      FeatureFlagsCubit(
        active: FeatureFlags(profile: profile, flags: [_flag, _notBuilt]),
        store: store,
      );

  test('lists every flag with its default', () async {
    final view = await _loaded(cubit());
    expect(view.rows.map((r) => r.flag.key), ['x', 'gone']);
    expect(view.rows.first.on, isTrue);
    expect(view.rows.first.overridden, isFalse);
    expect(view.rows.first.subtitle, 'Offer X · App Store: off');
    expect(view.rows.last.builtIn, isFalse);
    expect(view.rows.last.on, isFalse);
    expect(view.rows.last.subtitle, FeatureFlagsCopy.notBuilt);
    expect(view.changedSinceLaunch, isFalse);
  });

  test('a switch is saved and asks for a restart', () async {
    final c = cubit();
    await _loaded(c);
    await c.set(_flag, false);
    expect(await store.read(), {'x': false});
    expect(c.state.rows.first.on, isFalse);
    expect(c.state.rows.first.overridden, isTrue);
    expect(c.state.changedSinceLaunch, isTrue);
    expect(c.state.anyOverridden, isTrue);

    // Back to the default: the override is dropped.
    await c.set(_flag, true);
    expect(await store.read(), isEmpty);
    expect(c.state.changedSinceLaunch, isFalse);
  });

  test('reset clears every override', () async {
    await store.write('x', false);
    final c = cubit();
    final view = await _loaded(c);
    expect(view.rows.first.on, isFalse);
    // The app started with the default; the saved switch waits for a
    // restart.
    expect(view.changedSinceLaunch, isTrue);
    await c.reset();
    expect(await store.read(), isEmpty);
    expect(c.state.rows.first.on, isTrue);
  });

  test('flags not built in cannot be switched', () async {
    final c = cubit();
    await _loaded(c);
    await c.set(_notBuilt, true);
    expect(await store.read(), isEmpty);
  });

  test('a store build saves nothing', () async {
    final c = cubit(profile: BuildProfile.store);
    await _loaded(c);
    await c.set(_flag, true);
    await c.reset();
    expect(await store.read(), isEmpty);
    expect(c.state.rows.first.on, isFalse);
  });
}
