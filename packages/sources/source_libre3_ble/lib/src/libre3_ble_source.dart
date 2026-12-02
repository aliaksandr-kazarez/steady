import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:steady_core/steady_core.dart';

import 'ports.dart';
import 'protocol/data_plane.dart';
import 'protocol/records.dart';

/// A Libre 3 read directly over Bluetooth: a live value every minute plus
/// the sensor's 5-minute history records.
///
/// Runs in pure Dart and is tested against a fake sensor; it has not yet
/// talked to a real one, and the app does not register it yet.
final class Libre3BleSource implements GlucoseSource {
  Libre3BleSource({
    required this._transport,
    required this._authorizer,
    required this._pairer,
    required this._store,
    required this._clock,
    void Function(String message)? log,
  }) : _log = log ?? ((_) {});

  static const _glucoseHead = 15;
  static const _glucoseFrame = 35;

  /// The sensor shows no values in its first hour.
  static const warmupMinutes = 60;

  final Libre3BleTransport _transport;
  final Libre3Authorizer _authorizer;
  final Libre3Pairer _pairer;
  final Libre3PairingStore _store;
  final Clock _clock;
  final void Function(String) _log;

  final _status = Latest<SourceStatus>(const SourceStatus.needsSetup());
  final _live = StreamController<List<GlucoseReading>>.broadcast();
  final _subscriptions = <StreamSubscription<Uint8List>>[];

  /// Readings by sensor minute, so a repeated frame never makes a duplicate.
  final _history = SplayTreeMap<int, GlucoseReading>();
  final _minutes = SplayTreeMap<int, GlucoseReading>();

  Libre3Pairing? _pairing;
  DataPlaneCrypto? _crypto;
  var _glucoseParts = BytesBuilder();

  @override
  SourceId get id => SourceId.libre3Ble;

  @override
  SourceCapabilities get capabilities => const SourceCapabilities(
    live: true,
    historyDepth: Duration(days: 15),
    needsBluetooth: true,
    background: true,
  );

  @override
  Stream<SourceStatus> get status => _status.stream;

  /// Reconnects to the sensor paired earlier, if there is one. Call once
  /// after creating the source.
  Future<void> start() async {
    final pairing = await _store.load();
    if (pairing == null) return;
    try {
      await _connect(pairing);
    } on SourceException catch (e) {
      _status.value = SourceStatus.error(e.kind, detail: e.message);
    }
  }

  Future<void> _connect(Libre3Pairing initial) async {
    var pairing = initial;
    await _closeLink();
    _pairing = pairing;
    _status.value = const SourceStatus.connecting();
    await _transport.connect(pairing.bleAddress);
    final authorization = await _authorizer.authorize(_transport, pairing);
    if (authorization.authKey != null) {
      _pairing = pairing = pairing.withAuthorization(authorization);
      await _store.save(pairing);
    }
    _crypto = DataPlaneCrypto(authorization.keys);
    void listen(Libre3Characteristic c, void Function(Uint8List) handler) {
      _subscriptions.add(
        _transport
            .notifications(c)
            .listen(handler, onError: (Object e) => _log('$c: $e')),
      );
    }

    listen(Libre3Characteristic.patchStatus, _onPatchStatus);
    listen(Libre3Characteristic.historicData, _onHistoricData);
    listen(Libre3Characteristic.glucoseData, _onGlucoseData);
    _status.value = const SourceStatus.connected();
  }

  Future<void> _closeLink() async {
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
    _crypto = null;
    _glucoseParts = BytesBuilder();
  }

  Uint8List? _decrypt(List<int> frame, PacketKind kind) {
    final plain = _crypto?.decrypt(frame, preferred: kind);
    if (plain == null) _log('${kind.name}: frame did not decrypt');
    return plain;
  }

  /// The instant of sensor minute [lifeCount]. The first frame fixes the
  /// sensor's start, so later frames get stable times whenever they arrive.
  DateTime _timeOf(int lifeCount, {required int currentLifeCount}) {
    var pairing = _pairing!;
    if (pairing.sensorStart == null) {
      pairing = pairing.withSensorStart(
        _clock().toUtc().subtract(Duration(minutes: currentLifeCount)),
      );
      _pairing = pairing;
      unawaited(_store.save(pairing));
    }
    return pairing.sensorStart!.add(Duration(minutes: lifeCount));
  }

  void _onPatchStatus(Uint8List frame) {
    final plain = _decrypt(frame, PacketKind.patchStatus);
    if (plain == null) return;
    final PatchStatus status;
    try {
      status = PatchStatus.parse(plain);
    } on FormatException catch (e) {
      return _log(e.message);
    }
    if (status.ended) {
      _status.value = SourceStatus.error(
        SourceErrorKind.sensorEnded,
        detail: 'error ${status.errorData}, state ${status.patchState}',
      );
    }
  }

  void _onGlucoseData(Uint8List part) {
    // One reading arrives as two notifications: 15 bytes, then 20. The
    // sizes keep the two halves in step after a lost notification.
    if (part.length == _glucoseHead || part.length == _glucoseFrame) {
      _glucoseParts = BytesBuilder();
    } else if (_glucoseParts.length != _glucoseHead ||
        part.length != _glucoseFrame - _glucoseHead) {
      _glucoseParts = BytesBuilder();
      return _log('glucoseData: stray ${part.length}-byte notification');
    }
    _glucoseParts.add(part);
    if (_glucoseParts.length < _glucoseFrame) return;
    final plain = _decrypt(_glucoseParts.takeBytes(), PacketKind.glucoseData);
    if (plain == null) return;
    final RealtimeGlucose frame;
    try {
      frame = RealtimeGlucose.parse(plain);
    } on FormatException catch (e) {
      return _log(e.message);
    }
    final fresh = <GlucoseReading>[];
    _addHistory(
      frame.historicalLifeCount,
      frame.historical,
      currentLifeCount: frame.lifeCount,
      into: fresh,
    );
    final mgdl = frame.currentMgdl;
    if (mgdl != null &&
        frame.lifeCount >= warmupMinutes &&
        !_minutes.containsKey(frame.lifeCount)) {
      final reading = GlucoseReading(
        time: _timeOf(frame.lifeCount, currentLifeCount: frame.lifeCount),
        mgdl: mgdl,
        source: id,
        kind: ReadingKind.live,
        trend: frame.trend,
      );
      _minutes[frame.lifeCount] = reading;
      fresh.add(reading);
    }
    _emit(fresh);
  }

  void _onHistoricData(Uint8List frame) {
    final plain = _decrypt(frame, PacketKind.historicData);
    if (plain == null) return;
    final HistoricalPage page;
    try {
      page = HistoricalPage.parse(plain);
    } on FormatException catch (e) {
      return _log(e.message);
    }
    // A page cannot fix the sensor's start: it says nothing about now.
    if (_pairing?.sensorStart == null) return _log('history before any live');
    final fresh = <GlucoseReading>[];
    for (var i = 0; i < page.values.length; i++) {
      _addHistory(
        page.lifeCountAt(i),
        page.values[i],
        currentLifeCount: 0,
        into: fresh,
      );
    }
    _emit(fresh);
  }

  void _addHistory(
    int lifeCount,
    PackedGlucose word, {
    required int currentLifeCount,
    required List<GlucoseReading> into,
  }) {
    final mgdl = word.displayMgdl;
    if (mgdl == null ||
        lifeCount < warmupMinutes ||
        _history.containsKey(lifeCount)) {
      return;
    }
    final reading = GlucoseReading(
      time: _timeOf(lifeCount, currentLifeCount: currentLifeCount),
      mgdl: mgdl,
      source: id,
    );
    _history[lifeCount] = reading;
    into.add(reading);
  }

  void _emit(List<GlucoseReading> fresh) {
    if (fresh.isEmpty) return;
    fresh.sort(_byTimeThenKind);
    if (_status.value.state != SourceState.error) {
      _status.value = const SourceStatus.connected();
    }
    _live.add(List.unmodifiable(fresh));
  }

  static int _byTimeThenKind(GlucoseReading a, GlucoseReading b) {
    final byTime = a.time.compareTo(b.time);
    return byTime != 0 ? byTime : a.kind.index.compareTo(b.kind.index);
  }

  /// Returns what the sensor has delivered since the app connected to it.
  /// Older records need a backfill request, which is not built yet.
  @override
  Future<List<GlucoseReading>> fetch(DateTime from, DateTime to) async {
    if (_pairing == null) {
      throw const SourceException(
        SourceErrorKind.unavailable,
        'No sensor is paired',
      );
    }
    final range = TimeRange(from, to);
    return [
      ..._history.values,
      ..._minutes.values,
    ].where((r) => range.contains(r.time)).toList()..sort(_byTimeThenKind);
  }

  @override
  Stream<List<GlucoseReading>> watch() => _live.stream;

  @override
  SourceSetupFlow createSetupFlow() => HandlerSetupFlow(
    initial: const SetupInfo(
      title: 'This takes over your sensor',
      body:
          'A Libre 3 sensor sends readings to one app at a time. After '
          'pairing here, the official app stops receiving readings, so its '
          'alarms and its sharing stop too. Steady has no alarms.',
      isWarning: true,
    ),
    failureTitle: 'Could not connect to the sensor',
    onInput: (current, input, emit) async {
      if (current is SetupInfo || current is SetupFailed) {
        return const SetupScanSensor(
          title: 'Scan your sensor',
          body: 'Hold the top of your phone against the sensor.',
        );
      }
      emit(const SetupSearching(title: 'Connecting to the sensor'));
      try {
        final pairing = await _pairer.pair();
        await _store.save(pairing);
        _history.clear();
        _minutes.clear();
        await _connect(pairing);
      } on SourceException catch (e) {
        _status.value = SourceStatus.error(e.kind, detail: e.message);
        rethrow;
      }
      return const SetupDone(title: 'Sensor connected');
    },
  );

  @override
  Future<void> disconnect() async {
    await _closeLink();
    await _transport.disconnect();
    await _store.clear();
    _pairing = null;
    _history.clear();
    _minutes.clear();
    _status.value = const SourceStatus.needsSetup();
  }

  /// Releases the source. It cannot be used afterwards.
  Future<void> dispose() async {
    await _closeLink();
    await _status.close();
    await _live.close();
  }
}
