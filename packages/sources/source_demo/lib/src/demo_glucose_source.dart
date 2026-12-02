import 'dart:async';

import 'package:steady_core/steady_core.dart';

import 'demo_model.dart';

/// A simulated sensor. History is one reading every five minutes up to the
/// clock's "now"; live is one reading a minute. Everything is a pure
/// function of [seed] and the injected clock, so tests, goldens and
/// screenshots always see the same curve.
final class DemoGlucoseSource implements GlucoseSource {
  /// With [connected] false the source waits for its setup flow, like a
  /// real one. [liveInterval] is how often `watch()` delivers a reading;
  /// tests leave the timer alone and call [tick] instead.
  DemoGlucoseSource({
    required this.clock,
    this.seed = 1,
    Duration utcOffset = Duration.zero,
    bool connected = true,
    this.liveInterval = const Duration(minutes: 1),
  }) : model = DemoModel(seed: seed, utcOffset: utcOffset),
       _status = Latest(
         connected
             ? const SourceStatus.connected()
             : const SourceStatus.needsSetup(),
       );

  final Clock clock;
  final int seed;
  final DemoModel model;
  final Duration liveInterval;
  final Latest<SourceStatus> _status;
  late final StreamController<List<GlucoseReading>> _live =
      StreamController<List<GlucoseReading>>.broadcast(
        onListen: _startTimer,
        onCancel: _stopTimer,
      );
  Timer? _timer;
  int? _lastLiveMinute;

  static const _historyStepMs = 5 * 60000;
  static const _minuteMs = 60000;

  @override
  SourceId get id => SourceId.demo;

  @override
  SourceCapabilities get capabilities => const SourceCapabilities(live: true);

  @override
  Stream<SourceStatus> get status => _status.stream;

  bool get _connected => _status.value.state == SourceState.connected;

  @override
  SourceSetupFlow createSetupFlow() => HandlerSetupFlow(
    initial: const SetupInfo(
      title: 'Try Steady with sample data',
      body:
          'Shows a simulated glucose curve so you can explore the app '
          'without a sensor. None of it is real data.',
      actionLabel: 'Use sample data',
    ),
    onInput: (current, input, emit) {
      _status.value = const SourceStatus.connected();
      return const SetupDone(title: 'Sample data is on');
    },
  );

  GlucoseReading _reading(int ms, ReadingKind kind) {
    final time = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    return GlucoseReading(
      time: time,
      mgdl: model.valueAt(time),
      kind: kind,
      source: id,
    );
  }

  @override
  Future<List<GlucoseReading>> fetch(DateTime from, DateTime to) async {
    if (!_connected) {
      throw const SourceException(
        SourceErrorKind.unavailable,
        'Sample data is not turned on',
      );
    }
    final now = clock().millisecondsSinceEpoch;
    final fromMs = from.millisecondsSinceEpoch;
    // Nothing from the future: history ends at the last five-minute mark.
    final toMs = to.millisecondsSinceEpoch <= now
        ? to.millisecondsSinceEpoch
        : now + 1;
    final out = <GlucoseReading>[];
    var t = (fromMs / _historyStepMs).ceil() * _historyStepMs;
    for (; t < toMs; t += _historyStepMs) {
      out.add(_reading(t, ReadingKind.history));
    }
    return out;
  }

  @override
  Stream<List<GlucoseReading>> watch() => _live.stream;

  /// Delivers the live reading for the clock's current minute to `watch()`
  /// listeners, once per minute at most. Returns it, or null when nothing
  /// was delivered.
  GlucoseReading? tick() {
    if (!_connected || _live.isClosed) return null;
    final minute = clock().millisecondsSinceEpoch ~/ _minuteMs;
    if (minute == _lastLiveMinute) return null;
    _lastLiveMinute = minute;
    final reading = _reading(minute * _minuteMs, ReadingKind.live);
    _live.add([reading]);
    return reading;
  }

  void _startTimer() {
    _timer ??= Timer.periodic(liveInterval, (_) => tick());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  Future<void> disconnect() async {
    _status.value = const SourceStatus.needsSetup();
  }

  /// Stops the live timer and closes the streams.
  Future<void> dispose() async {
    _stopTimer();
    await _live.close();
    await _status.close();
  }
}
