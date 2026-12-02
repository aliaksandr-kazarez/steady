import 'package:steady_core/steady_core.dart' as core;
import 'package:steady_features/steady_features.dart';
import 'package:steady_ui/steady_ui.dart' as ui;

/// Maps a source row to the design system's status model.
ui.SourceStatus uiSourceStatus(SourceRowState row) => ui.SourceStatus(
  name: row.name,
  state: switch (row.state) {
    core.SourceState.needsSetup => ui.SourceState.needsSetup,
    core.SourceState.connecting => ui.SourceState.connecting,
    core.SourceState.connected => ui.SourceState.connected,
    core.SourceState.stale => ui.SourceState.stale,
    core.SourceState.error => ui.SourceState.error,
  },
  detail: row.statusText,
);
