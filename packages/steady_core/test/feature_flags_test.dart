import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:test/test.dart';

const _flag = FeatureFlag(
  key: 'x',
  title: 'X',
  description: 'An example.',
  testDefault: true,
  storeDefault: false,
);

const _notBuilt = FeatureFlag(
  key: 'gone',
  title: 'Gone',
  description: 'Left out of this build.',
  testDefault: true,
  storeDefault: true,
  builtIn: false,
);

void main() {
  group('BuildProfile.parse', () {
    test('reads test, in any case', () {
      expect(BuildProfile.parse('test'), BuildProfile.test);
      expect(BuildProfile.parse(' TEST '), BuildProfile.test);
    });

    test('anything else is a store build', () {
      for (final name in ['store', '', 'tset', 'debug']) {
        expect(BuildProfile.parse(name), BuildProfile.store, reason: name);
      }
    });
  });

  group('FeatureFlags', () {
    test('uses the profile default', () {
      final test = FeatureFlags(profile: BuildProfile.test, flags: [_flag]);
      final store = FeatureFlags(profile: BuildProfile.store, flags: [_flag]);
      expect(test.isOn(_flag), isTrue);
      expect(store.isOn(_flag), isFalse);
    });

    test('a test build follows the override', () {
      final flags = FeatureFlags(
        profile: BuildProfile.test,
        flags: [_flag],
        overrides: {'x': false},
      );
      expect(flags.isOn(_flag), isFalse);
      expect(flags.isOverridden(_flag), isTrue);
      expect(flags.editable, isTrue);
    });

    test('an override equal to the default is not an override', () {
      final flags = FeatureFlags(
        profile: BuildProfile.test,
        flags: [_flag],
        overrides: {'x': true},
      );
      expect(flags.isOverridden(_flag), isFalse);
    });

    test('a store build ignores overrides', () {
      final flags = FeatureFlags(
        profile: BuildProfile.store,
        flags: [_flag],
        overrides: {'x': true},
      );
      expect(flags.isOn(_flag), isFalse);
      expect(flags.overrides, isEmpty);
      expect(flags.editable, isFalse);
    });

    test('a feature not built in is off whatever the override', () {
      final flags = FeatureFlags(
        profile: BuildProfile.test,
        flags: [_notBuilt],
        overrides: {'gone': true},
      );
      expect(flags.isOn(_notBuilt), isFalse);
      expect(flags.isOverridden(_notBuilt), isFalse);
    });

    test('LibreLinkUp is offered to new setups in every build', () {
      expect(FeatureFlags.store().isOn(SteadyFlags.libreLinkUp), isTrue);
      expect(
        FeatureFlags(profile: BuildProfile.test).isOn(SteadyFlags.libreLinkUp),
        isTrue,
      );
    });

    test('flag keys are unique', () {
      final keys = SteadyFlags.all.map((f) => f.key).toList();
      expect(keys.toSet(), hasLength(keys.length));
    });
  });

  group('KeyValueFeatureFlagStore', () {
    test('writes, reads back and removes overrides', () async {
      final kv = InMemorySecretStore();
      final store = KeyValueFeatureFlagStore(kv);
      expect(await store.read(), isEmpty);

      await store.write('a', true);
      await store.write('b', false);
      expect(await store.read(), {'a': true, 'b': false});

      await store.write('a', null);
      expect(await store.read(), {'b': false});

      await store.write('b', null);
      expect(kv.values, isEmpty);
    });

    test('clear removes everything', () async {
      final store = KeyValueFeatureFlagStore(InMemorySecretStore());
      await store.write('a', true);
      await store.clear();
      expect(await store.read(), isEmpty);
    });

    test('a damaged value reads as no overrides', () async {
      for (final raw in ['not json', '[1]', '{"a": "yes", "b": true}']) {
        final store = KeyValueFeatureFlagStore(
          InMemorySecretStore({'feature_flags': raw}),
        );
        expect(
          await store.read(),
          raw.contains('"b"') ? {'b': true} : isEmpty,
          reason: raw,
        );
      }
    });
  });
}
