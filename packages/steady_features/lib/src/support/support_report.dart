import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import '../copy/range_copy.dart';
import '../copy/shell_copy.dart';
import 'redact.dart';

/// Which Settings row opened the support screen.
enum SupportKind { feedback, issue }

/// The app and the phone it runs on, as the platform reports them.
@immutable
final class DeviceFacts {
  const DeviceFacts({
    required this.appVersion,
    required this.profile,
    required this.system,
    required this.model,
    required this.locale,
    required this.timeZone,
  });

  /// "26.12.1 (2612040512)".
  final String appVersion;

  /// Test or store build.
  final BuildProfile profile;

  /// "iOS 18.1", "Android 14".
  final String system;

  /// "iPhone16,2", "Google Pixel 8".
  final String model;

  /// "en_GB".
  final String locale;

  /// "Europe/Warsaw" or "CET, UTC+01:00".
  final String timeZone;
}

/// One plain-text file of a report, shown in full before sending.
@immutable
final class SupportFile {
  const SupportFile(this.name, this.text);
  final String name;
  final String text;

  @override
  bool operator ==(Object other) =>
      other is SupportFile && other.name == name && other.text == text;

  @override
  int get hashCode => Object.hash(name, text);

  @override
  String toString() => '$name (${text.length} chars)';
}

/// The parts the person can switch on or off.
@immutable
final class SupportChoices {
  const SupportChoices({
    this.device = true,
    this.log = false,
    this.settings = false,
  });

  /// App version, build and phone: on unless switched off.
  final bool device;

  /// The diagnostics log, redacted: off unless switched on, each time.
  final bool log;

  /// Units, target range, data source and switches: off unless switched
  /// on, each time.
  final bool settings;

  bool get any => device || log || settings;

  SupportChoices copyWith({bool? device, bool? log, bool? settings}) =>
      SupportChoices(
        device: device ?? this.device,
        log: log ?? this.log,
        settings: settings ?? this.settings,
      );

  @override
  bool operator ==(Object other) =>
      other is SupportChoices &&
      other.device == device &&
      other.log == log &&
      other.settings == settings;

  @override
  int get hashCode => Object.hash(device, log, settings);
}

/// A ready email: who it goes to, its subject and text, and the zip, if
/// anything was chosen to go with it.
@immutable
final class SupportEmail {
  const SupportEmail({
    required this.to,
    required this.subject,
    required this.body,
    this.attachment,
    this.attachmentName,
  });

  final String to;
  final String subject;
  final String body;

  /// Zip bytes, or null when only the message goes.
  final List<int>? attachment;
  final String? attachmentName;
}

/// Where reports go.
const supportAddress = 'support@nandefined.org';

/// The largest attachment; mail servers commonly take 20 to 25 MB.
const supportMaxBytes = 5 * 1024 * 1024;

/// Builds the files of a report from what the person chose. Glucose
/// readings and Health data are never part of it; the log is redacted.
final class SupportReportBuilder {
  const SupportReportBuilder({required this.device});

  final DeviceFacts device;

  /// The files, in the order they are shown and zipped. [log] is oldest
  /// first.
  List<SupportFile> files({
    required SupportKind kind,
    required String message,
    required SupportChoices choices,
    required DateTime now,
    List<String> log = const [],
    AppSettings? settings,
    String? sourceName,
  }) => [
    if (message.trim().isNotEmpty) SupportFile('message.txt', message.trim()),
    if (choices.device) SupportFile('app.txt', _deviceText(kind, now)),
    if (choices.settings && settings != null)
      SupportFile('settings.txt', _settingsText(settings, sourceName)),
    if (choices.log)
      SupportFile(
        'log.txt',
        log.isEmpty ? '(empty)' : log.map(redact).join('\n'),
      ),
  ];

  String _deviceText(SupportKind kind, DateTime now) => [
    'Report: ${kind.name}',
    'Created: ${formatTimestamp(now)}',
    'App: Steady ${device.appVersion}',
    'Build type: ${device.profile.name} build',
    'System: ${device.system}',
    'Phone: ${device.model}',
    'Language: ${device.locale}',
    'Time zone: ${device.timeZone}',
  ].join('\n');

  String _settingsText(AppSettings s, String? sourceName) => [
    'Units: ${s.unit.label}',
    'Target range: ${RangeCopy.name(s.rangePreset)}, '
        '${ShellCopy.range(s.targetRange, s.unit)}',
    'Glucose source: ${sourceName ?? 'none'}',
    'Live Activity: ${_onOff(s.liveActivity)}',
    'Get new reads online: ${_onOff(s.onlineReads)}',
  ].join('\n');

  /// "Steady feedback, 26.12.1 (2612040512)".
  String subject(SupportKind kind) =>
      '${kind == SupportKind.feedback ? 'Steady feedback' : 'Steady issue report'}'
      ', ${device.appVersion}';

  /// The message, with the version and phone under it when the person
  /// left those in.
  String body(String message, SupportChoices choices) => [
    message.trim(),
    if (choices.device)
      '\n--\nSteady ${device.appVersion} · ${device.system} · '
          '${device.model}',
  ].join('\n');

  /// The whole email: the zip goes along when anything besides the
  /// message was chosen.
  SupportEmail email({
    required SupportKind kind,
    required String message,
    required SupportChoices choices,
    required List<SupportFile> files,
    required DateTime now,
    int maxBytes = supportMaxBytes,
  }) {
    final attach = choices.any && files.any((f) => f.name != 'message.txt');
    return SupportEmail(
      to: supportAddress,
      subject: subject(kind),
      body: body(message, choices),
      attachment: attach ? zipFiles(files, maxBytes: maxBytes) : null,
      attachmentName: attach ? 'steady-report-${_stamp(now)}.zip' : null,
    );
  }
}

/// The files as one zip. A log that would make it bigger than [maxBytes]
/// loses its oldest lines first.
List<int> zipFiles(List<SupportFile> files, {int maxBytes = supportMaxBytes}) {
  var current = files;
  while (true) {
    final bytes = _zip(current);
    if (bytes.length <= maxBytes) return bytes;
    final i = current.indexWhere((f) => f.name == 'log.txt');
    final lines = i < 0 ? const <String>[] : current[i].text.split('\n');
    if (lines.length <= 1) {
      // Nothing left to drop: send without the log.
      return _zip([
        for (final f in current)
          if (f.name != 'log.txt') f,
      ]);
    }
    current = [
      for (final f in current)
        f.name == 'log.txt'
            ? SupportFile(
                'log.txt',
                lines.sublist(lines.length ~/ 2).join('\n'),
              )
            : f,
    ];
  }
}

List<int> _zip(List<SupportFile> files) {
  final archive = Archive();
  for (final f in files) {
    final data = utf8.encode(f.text);
    archive.addFile(ArchiveFile.bytes('steady-report/${f.name}', data));
  }
  return ZipEncoder().encodeBytes(archive);
}

String _onOff(bool v) => v ? 'on' : 'off';

/// "2612040612": the local time, like a build number.
String _stamp(DateTime t) {
  final l = t.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(l.year % 100)}${two(l.month)}${two(l.day)}'
      '${two(l.hour)}${two(l.minute)}';
}
