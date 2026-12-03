import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:steady_core/steady_core.dart';

/// Words on the test-build Feature flags screen.
abstract final class FeatureFlagsCopy {
  /// The row in Settings and the screen's title.
  static const title = 'Feature flags';

  /// The Settings section that holds the row, shown only in test builds.
  static const settingsHeader = 'Test build';

  static const settingsFooter =
      'Switch features that are still being tried, for testers only. '
      'Not in App Store builds.';

  static const reset = 'Reset all';

  static const footer =
      'Saved on this phone. Applies the next time Steady opens.';

  /// Above the list once something changed since launch.
  static const reopen =
      'Reopen Steady to apply: close it from the app switcher, then open '
      'it again.';

  static const notBuilt = 'Not in this build';

  /// Under a flag: what App Store builds do.
  static String storeDefault(bool on) =>
      on ? 'App Store: on' : 'App Store: off';
}

/// One flag as the screen shows it.
final class FeatureFlagRow {
  const FeatureFlagRow({
    required this.flag,
    required this.on,
    required this.overridden,
  });

  final FeatureFlag flag;

  /// The value the switch shows: the saved override or the default. It
  /// takes effect at the next launch.
  final bool on;

  /// Whether [on] differs from this build's default.
  final bool overridden;

  bool get builtIn => flag.builtIn;
  String get subtitle => flag.builtIn
      ? '${flag.description} · ${FeatureFlagsCopy.storeDefault(flag.storeDefault)}'
      : FeatureFlagsCopy.notBuilt;
}

final class FeatureFlagsView {
  const FeatureFlagsView({
    this.loaded = false,
    this.rows = const [],
    this.changedSinceLaunch = false,
  });

  final bool loaded;
  final List<FeatureFlagRow> rows;

  /// Whether the saved switches differ from what this run of the app
  /// uses, so a restart is needed to apply them.
  final bool changedSinceLaunch;

  bool get anyOverridden => rows.any((r) => r.overridden);
}

/// The Feature flags screen: switches for every flag in a test build,
/// saved on the phone and applied at the next launch.
final class FeatureFlagsCubit extends Cubit<FeatureFlagsView> {
  FeatureFlagsCubit({required this.active, required this.store})
    : super(const FeatureFlagsView()) {
    unawaited(_load());
  }

  /// The flags this run of the app started with.
  final FeatureFlags active;
  final FeatureFlagStore store;

  Future<void> _load() async {
    final saved = await store.read();
    if (isClosed) return;
    final next = FeatureFlags(
      profile: active.profile,
      flags: active.flags,
      overrides: saved,
    );
    emit(
      FeatureFlagsView(
        loaded: true,
        rows: [
          for (final f in active.flags)
            FeatureFlagRow(
              flag: f,
              on: next.isOn(f),
              overridden: next.isOverridden(f),
            ),
        ],
        changedSinceLaunch: active.flags.any(
          (f) => next.isOn(f) != active.isOn(f),
        ),
      ),
    );
  }

  /// Saves [on] for [flag]; a value equal to the default drops the
  /// override, so a later change of default reaches this phone.
  Future<void> set(FeatureFlag flag, bool on) async {
    if (!active.editable || !flag.builtIn) return;
    await store.write(
      flag.key,
      on == flag.defaultFor(active.profile) ? null : on,
    );
    await _load();
  }

  /// Back to this build's defaults.
  Future<void> reset() async {
    if (!active.editable) return;
    await store.clear();
    await _load();
  }
}
