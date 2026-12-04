import 'dart:async';
import 'dart:collection';

import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/shell_copy.dart';
import '../sources/sources_cubit.dart';
import '../support/redact.dart';

@immutable
final class LogLine {
  const LogLine(this.time, this.tag, this.message);
  final DateTime time;
  final String tag;
  final String message;

  @override
  String toString() => '${formatTimestamp(time)} [$tag] $message';
}

/// A local, in-memory ring buffer of shell events (source status changes,
/// setup steps, sync results) for the diagnostics screen. It never leaves
/// the device unless the person copies or emails it, so it holds events,
/// states and counts, never readings: every line is redacted on the way in
/// (glucose values, email addresses, tokens, ids), as a second net behind
/// callers that log no values.
final class DiagnosticsLog implements DiagnosticsSink {
  DiagnosticsLog({required this.clock, this.capacity = 500});

  final Clock clock;
  final int capacity;
  final _lines = Queue<LogLine>();
  final _changes = StreamController<void>.broadcast(sync: true);

  List<LogLine> get lines => List.unmodifiable(_lines);

  Stream<void> get changes => _changes.stream;

  @override
  void add(String tag, String message) {
    _lines.addLast(LogLine(clock(), tag, redact(message)));
    while (_lines.length > capacity) {
      _lines.removeFirst();
    }
    _changes.add(null);
  }

  String asText() => _lines.join('\n');
}
