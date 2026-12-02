import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/shell_copy.dart';
import '../sources/source_catalog.dart';
import 'diagnostics_log.dart';

/// A label and value pair on the diagnostics screen.
@immutable
final class DiagnosticsFact {
  const DiagnosticsFact(this.label, this.value);
  final String label;
  final String value;

  @override
  bool operator ==(Object other) =>
      other is DiagnosticsFact && other.label == label && other.value == value;

  @override
  int get hashCode => Object.hash(label, value);

  @override
  String toString() => '$label: $value';
}

@immutable
final class DiagnosticsState {
  const DiagnosticsState({
    this.loading = true,
    this.source = const [],
    this.samples = const [],
    this.log = const [],
  });

  final bool loading;

  /// Facts about the active source and its sync.
  final List<DiagnosticsFact> source;

  /// The newest stored readings, newest first, as
  /// "HH:mm:ss  value unit  kind" lines.
  final List<String> samples;

  /// Newest log lines first.
  final List<String> log;

  /// Everything above as plain text, for the Copy action.
  String get report => [
    'Steady diagnostics',
    ...source.map((f) => f.toString()),
    '',
    'Latest readings (${samples.length}):',
    ...samples,
    '',
    'Log:',
    ...log,
  ].join('\n');
}

/// Collects what is needed to troubleshoot a source on a device: its status
/// and capabilities, the sync cursor, the last raw readings and the log.
final class DiagnosticsCubit extends Cubit<DiagnosticsState> {
  DiagnosticsCubit({
    required this.catalog,
    required this.settings,
    required this.readings,
    required this.log,
    required this.clock,
    this.syncState,
    this.sampleCount = 30,
  }) : super(const DiagnosticsState()) {
    for (final o in catalog.options) {
      _subs.add(
        o.source.status.listen((s) {
          final changed = _status[o.id] != s;
          _status[o.id] = s;
          if (changed && !state.loading) refresh();
        }),
      );
    }
  }

  final SourceCatalog catalog;
  final SettingsStore settings;
  final GlucoseRepository readings;
  final DiagnosticsLog log;
  final SyncStateStore? syncState;
  final Clock clock;
  final int sampleCount;
  final _status = <SourceId, SourceStatus>{};
  final _subs = <StreamSubscription<SourceStatus>>[];

  Future<void> refresh() async {
    final s = await settings.read();
    final now = clock();
    final option = catalog.byId(s.activeSource);
    final facts = <DiagnosticsFact>[
      DiagnosticsFact('Active source', option?.name ?? 'None'),
      DiagnosticsFact('Units', s.unit.label),
      DiagnosticsFact('Target range', ShellCopy.range(s.targetRange, s.unit)),
    ];
    var samples = <String>[];
    if (option != null) {
      final src = option.source;
      final status = _status[src.id] ?? const SourceStatus.connecting();
      final caps = src.capabilities;
      facts.addAll([
        DiagnosticsFact('Source id', src.id.value),
        DiagnosticsFact('Status', ShellCopy.sourceState(status)),
        if (status.detail != null) DiagnosticsFact('Detail', status.detail!),
        DiagnosticsFact('Live', caps.live ? 'yes' : 'no'),
        DiagnosticsFact('Background delivery', caps.background ? 'yes' : 'no'),
      ]);
      final sync = await syncState?.read(src.id);
      if (sync != null) {
        facts.addAll([
          DiagnosticsFact(
            'Sync cursor',
            sync.cursor == null ? 'none' : formatTimestamp(sync.cursor!),
          ),
          DiagnosticsFact(
            'Last sync',
            sync.lastSuccess == null
                ? 'never'
                : formatAgo(sync.lastSuccess!, now),
          ),
          if (sync.lastError != null)
            DiagnosticsFact('Last sync error', sync.lastError!),
        ]);
      }
      final raw = await readings.raw(
        now.subtract(const Duration(hours: 24)),
        now.add(const Duration(minutes: 1)),
        source: src.id,
      );
      facts.add(DiagnosticsFact('Readings, last 24 h', '${raw.length}'));
      if (raw.isNotEmpty) {
        facts.add(
          DiagnosticsFact('Newest reading', formatAgo(raw.last.time, now)),
        );
      }
      samples = [
        for (final r in raw.reversed.take(sampleCount))
          '${formatTimestamp(r.time).substring(11)}  '
              '${s.unit.format(r.mgdl)} ${s.unit.label}  ${r.kind.name}'
              '${r.trend == null ? '' : '  ${r.trend!.name}'}',
      ];
    }
    if (isClosed) return;
    emit(
      DiagnosticsState(
        loading: false,
        source: facts,
        samples: samples,
        log: [for (final l in log.lines.reversed) l.toString()],
      ),
    );
  }

  @override
  Future<void> close() async {
    for (final s in _subs) {
      await s.cancel();
    }
    return super.close();
  }
}
