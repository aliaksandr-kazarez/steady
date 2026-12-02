import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/shell_copy.dart';
import 'setup_cubit.dart';
import 'source_catalog.dart';

/// One row of the source list.
@immutable
final class SourceRowState {
  const SourceRowState({
    required this.id,
    required this.name,
    required this.description,
    required this.tag,
    required this.state,
    required this.statusText,
    required this.active,
  });

  final SourceId id;
  final String name;
  final String description;
  final String? tag;
  final SourceState state;
  final String statusText;

  /// True for the one source in use.
  final bool active;

  @override
  bool operator ==(Object other) =>
      other is SourceRowState &&
      other.id == id &&
      other.name == name &&
      other.description == description &&
      other.tag == tag &&
      other.state == state &&
      other.statusText == statusText &&
      other.active == active;

  @override
  int get hashCode =>
      Object.hash(id, name, description, tag, state, statusText, active);
}

@immutable
final class SourcesState {
  const SourcesState({required this.rows, this.active});

  final List<SourceRowState> rows;
  final SourceId? active;

  SourceRowState? get activeRow {
    for (final r in rows) {
      if (r.active) return r;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is SourcesState &&
      other.active == active &&
      _listEquals(other.rows, rows);

  @override
  int get hashCode => Object.hash(active, Object.hashAll(rows));
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The list of glucose sources, their live status and which one is active.
/// Starting a setup returns a [SetupCubit]; when it finishes, the source
/// becomes the active one and onboarding is marked complete.
final class SourcesCubit extends Cubit<SourcesState> {
  SourcesCubit({required this.catalog, required this.settings, this.log})
    : super(SourcesState(rows: _rows(catalog, {}, null))) {
    for (final o in catalog.options) {
      _subs.add(
        o.source.status.listen((s) {
          _status[o.id] = s;
          log?.add(
            'source',
            '${o.id}: ${s.state.name}'
                '${s.error == null ? '' : ' (${s.error!.name})'}'
                '${s.detail == null ? '' : ' ${s.detail}'}',
          );
          _emit();
        }),
      );
    }
    _subs.add(
      settings.watch().listen((s) {
        _active = s.activeSource;
        _emit();
      }),
    );
  }

  final SourceCatalog catalog;
  final SettingsStore settings;
  final DiagnosticsSink? log;
  final _status = <SourceId, SourceStatus>{};
  SourceId? _active;
  final _subs = <StreamSubscription<Object?>>[];

  static List<SourceRowState> _rows(
    SourceCatalog catalog,
    Map<SourceId, SourceStatus> status,
    SourceId? active,
  ) => [
    for (final o in catalog.options)
      () {
        final s = status[o.id] ?? const SourceStatus.needsSetup();
        return SourceRowState(
          id: o.id,
          name: o.name,
          description: o.description,
          tag: o.tag,
          state: s.state,
          statusText: ShellCopy.sourceState(s),
          active: o.id == active,
        );
      }(),
  ];

  void _emit() {
    if (isClosed) return;
    emit(SourcesState(rows: _rows(catalog, _status, _active), active: _active));
  }

  /// Starts the setup flow of [id]. The caller owns the returned Cubit and
  /// closes it when the setup screen goes away.
  SetupCubit startSetup(SourceId id) {
    final option = catalog.byId(id);
    if (option == null) throw ArgumentError('Unknown source $id');
    log?.add('setup', '$id: started');
    return SetupCubit(
      flow: option.source.createSetupFlow(),
      sourceName: option.name,
      onDone: () => activate(id),
      log: log,
    );
  }

  /// Makes [id] the source in use and completes onboarding.
  Future<void> activate(SourceId id) async {
    final current = await settings.read();
    log?.add('setup', '$id: active');
    await settings.write(
      current.copyWith(activeSource: () => id, onboardingComplete: true),
    );
  }

  /// Forgets [id]'s connection. If it was active, no source is active.
  Future<void> disconnect(SourceId id) async {
    final option = catalog.byId(id);
    if (option == null) return;
    await option.source.disconnect();
    log?.add('source', '$id: disconnected');
    final current = await settings.read();
    if (current.activeSource == id) {
      await settings.write(current.copyWith(activeSource: () => null));
    }
  }

  @override
  Future<void> close() async {
    for (final s in _subs) {
      await s.cancel();
    }
    return super.close();
  }
}

/// Where the shell writes events for the diagnostics screen.
abstract interface class DiagnosticsSink {
  void add(String tag, String message);
}
