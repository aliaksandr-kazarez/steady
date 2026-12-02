import 'dart:async';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'ports.dart';

/// A device seen while scanning.
@immutable
final class Libre3ScanResult {
  const Libre3ScanResult({required this.deviceId, this.name});

  /// What the platform calls the device: its address on Android, an opaque
  /// identifier on iOS.
  final String deviceId;

  /// The advertised local name, when there is one.
  final String? name;
}

/// The phone's Bluetooth, as plainly as a plugin offers it. A thin adapter
/// over a Flutter BLE plugin implements it; [CentralLibre3Transport] adds
/// what is specific to the sensor. Failures are thrown as
/// `SourceException` (`bluetoothOff`, `permissionDenied`, ...).
abstract interface class Libre3BleCentral {
  /// Devices advertising [serviceUuid]. Scanning lasts while the stream is
  /// listened to.
  Stream<Libre3ScanResult> scan(String serviceUuid);

  /// Connects and discovers services.
  Future<void> connect(String deviceId);

  /// Turns on notifications for one characteristic.
  Future<void> subscribe(
    String deviceId,
    String serviceUuid,
    String characteristicUuid,
  );

  /// Every notification from [characteristicUuid] of [deviceId].
  Stream<Uint8List> values(String deviceId, String characteristicUuid);

  /// Writes with response.
  Future<void> write(
    String deviceId,
    String serviceUuid,
    String characteristicUuid,
    Uint8List value,
  );

  Future<void> disconnect(String deviceId);
}

/// [Libre3BleTransport] over a [Libre3BleCentral].
///
/// A sensor is found by the local name it advertises (its address without
/// colons), because iOS does not expose addresses and other sensors nearby
/// advertise the same service. The device it was found as is remembered,
/// so later connections skip the scan.
final class CentralLibre3Transport implements Libre3BleTransport {
  CentralLibre3Transport(
    this._central, {
    this.scanTimeout = const Duration(seconds: 60),
    this.stepTimeout = const Duration(seconds: 30),
  });

  final Libre3BleCentral _central;

  /// How long to look for the sensor before giving up.
  final Duration scanTimeout;

  /// How long one connect, subscribe or write may take.
  final Duration stepTimeout;

  final _knownDevices = <String, String>{};
  final _subscribing = <Libre3Characteristic, Future<void>>{};
  String? _deviceId;

  static String _nameOf(String bleAddress) =>
      bleAddress.replaceAll(':', '').toUpperCase();

  static String _serviceOf(Libre3Characteristic c) => switch (c) {
    Libre3Characteristic.secCertData ||
    Libre3Characteristic.secChallengeData ||
    Libre3Characteristic.secCommandResponse =>
      Libre3Characteristic.securityServiceUuid,
    _ => Libre3Characteristic.dataServiceUuid,
  };

  @override
  Future<void> connect(String bleAddress) async {
    await disconnect();
    final name = _nameOf(bleAddress);
    final known = _knownDevices[name];
    if (known != null) {
      try {
        await _step(_central.connect(known), SourceErrorKind.sensorNotFound);
        _deviceId = known;
        return;
      } on SourceException catch (e) {
        if (e.kind != SourceErrorKind.sensorNotFound &&
            e.kind != SourceErrorKind.unknown) {
          rethrow;
        }
        // The platform may have forgotten the device: look for it again.
        _knownDevices.remove(name);
      }
    }
    final found = await _find(name, bleAddress);
    await _step(_central.connect(found), SourceErrorKind.sensorNotFound);
    _knownDevices[name] = found;
    _deviceId = found;
  }

  Future<String> _find(String name, String bleAddress) async {
    try {
      final match = await _central
          .scan(Libre3Characteristic.dataServiceUuid)
          .firstWhere(
            (d) =>
                d.name?.toUpperCase() == name ||
                d.deviceId.toUpperCase() == bleAddress.toUpperCase(),
          )
          .timeout(scanTimeout);
      return match.deviceId;
    } on TimeoutException {
      throw const SourceException(
        SourceErrorKind.sensorNotFound,
        'sensor not in range',
      );
    } on StateError {
      // The scan ended without a match.
      throw const SourceException(
        SourceErrorKind.sensorNotFound,
        'sensor not in range',
      );
    }
  }

  @override
  Stream<Uint8List> notifications(Libre3Characteristic characteristic) {
    final deviceId = _connected();
    // Listen before asking for notifications, so none is missed, and let
    // writes wait until the sensor has acknowledged the subscription.
    final controller = StreamController<Uint8List>();
    StreamSubscription<Uint8List>? values;
    controller.onListen = () {
      values = _central
          .values(deviceId, characteristic.uuid)
          .listen(
            controller.add,
            onError: controller.addError,
            onDone: controller.close,
          );
      final subscribed = _subscribing[characteristic] ??= _step(
        _central.subscribe(
          deviceId,
          _serviceOf(characteristic),
          characteristic.uuid,
        ),
        SourceErrorKind.unknown,
      );
      subscribed.catchError((Object e) {
        _subscribing.remove(characteristic);
        if (!controller.isClosed) controller.addError(e);
      });
    };
    controller.onCancel = () => values?.cancel();
    return controller.stream;
  }

  @override
  Future<void> write(
    Libre3Characteristic characteristic,
    Uint8List value,
  ) async {
    final deviceId = _connected();
    for (final pending in _subscribing.values.toList()) {
      try {
        await pending;
      } on SourceException {
        // Reported on the notification stream that asked for it.
      }
    }
    await _step(
      _central.write(
        deviceId,
        _serviceOf(characteristic),
        characteristic.uuid,
        value,
      ),
      SourceErrorKind.unknown,
    );
  }

  @override
  Future<void> disconnect() async {
    final deviceId = _deviceId;
    _deviceId = null;
    _subscribing.clear();
    if (deviceId == null) return;
    try {
      await _central.disconnect(deviceId).timeout(stepTimeout);
    } on Object {
      // Already gone.
    }
  }

  String _connected() =>
      _deviceId ??
      (throw const SourceException(
        SourceErrorKind.sensorNotFound,
        'not connected',
      ));

  /// Bounds one platform call and turns anything it throws into a
  /// `SourceException`.
  Future<T> _step<T>(Future<T> call, SourceErrorKind onTimeout) async {
    try {
      return await call.timeout(stepTimeout);
    } on SourceException {
      rethrow;
    } on TimeoutException {
      throw SourceException(onTimeout, 'Bluetooth did not answer in time');
    } on Object catch (e) {
      throw SourceException(SourceErrorKind.unknown, '$e');
    }
  }
}
