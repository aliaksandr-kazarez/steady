import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_core/testing.dart';
import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

const _device = DeviceFacts(
  appVersion: '26.12.1 (2612040512)',
  profile: BuildProfile.test,
  system: 'iOS 18.1',
  model: 'iPhone16,2',
  locale: 'en_GB',
  timeZone: 'Europe/Warsaw',
);

final _now = DateTime(2026, 12, 4, 7, 12);

Map<String, String> _unzip(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  return {
    for (final f in archive.files)
      if (f.isFile) f.name: utf8.decode(f.content as List<int>),
  };
}

final class _Mailer implements SupportMailer {
  _Mailer(this.outcome);
  MailOutcome outcome;
  Object? throws;
  final composed = <SupportEmail>[];
  final shared = <SupportEmail>[];

  @override
  Future<MailOutcome> compose(SupportEmail email) async {
    composed.add(email);
    if (throws != null) throw throws!;
    return outcome;
  }

  @override
  Future<void> share(SupportEmail email) async => shared.add(email);
}

void main() {
  group('redact', () {
    const secrets = [
      'alex@example.com',
      'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl',
      '3f2c1a9e-7b4d-4c2e-9a1f-0e5d6c7b8a90',
      'a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6',
      'hunter2',
      's3cr3tT0ken',
      'sam/',
      '142 mg/dL',
      '7.9 mmol/L',
      '6,4 mmol/l',
    ];

    test('takes every known secret out of log lines', () {
      final lines = [
        'login failed for alex@example.com',
        'GET /llu/connections Authorization: Bearer s3cr3tT0ken',
        'token eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl',
        'patientId=3f2c1a9e-7b4d-4c2e-9a1f-0e5d6c7b8a90 synced',
        'device a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6 paired',
        '{"password": "hunter2"}',
        'opened '
            '/Users'
            '/sam/Library/Developer/db',
        'newest 142 mg/dL, before 7.9 mmol/L and 6,4 mmol/l',
      ];
      final out = lines.map(redact).join('\n');
      for (final s in secrets) {
        expect(out, isNot(contains(s)), reason: s);
      }
      expect(out, contains('[email]'));
      expect(out, contains('[value] mg/dL'));
      expect(out, contains('/Users/[user]/Library'));
    });

    test('leaves ordinary lines alone', () {
      const lines = [
        '2026-12-04 06:00:00 [sync] librelinkup: 12 new readings',
        '2026-12-04 06:00:00 [storage] opened db',
        'test build: librelinkup=on',
        'Status changed to connected',
      ];
      for (final l in lines) {
        expect(redact(l), l);
      }
    });
  });

  group('SupportReportBuilder', () {
    const builder = SupportReportBuilder(device: _device);

    test('only the message when nothing else is chosen', () {
      final files = builder.files(
        kind: SupportKind.feedback,
        message: '  Love it  ',
        choices: const SupportChoices(device: false),
        now: _now,
      );
      expect(files, [const SupportFile('message.txt', 'Love it')]);
      final email = builder.email(
        kind: SupportKind.feedback,
        message: 'Love it',
        choices: const SupportChoices(device: false),
        files: files,
        now: _now,
      );
      expect(email.to, 'support@nandefined.org');
      expect(email.subject, 'Steady feedback, 26.12.1 (2612040512)');
      expect(email.body, 'Love it');
      expect(email.attachment, isNull);
    });

    test('device facts by default; log and settings only when chosen', () {
      const choices = SupportChoices();
      expect(choices.device, isTrue);
      expect(choices.log, isFalse);
      expect(choices.settings, isFalse);
      final files = builder.files(
        kind: SupportKind.issue,
        message: 'Chart is blank',
        choices: choices,
        now: _now,
        log: const ['line'],
        settings: const AppSettings(),
      );
      expect(files.map((f) => f.name), ['message.txt', 'app.txt']);
      expect(files[1].text, contains('App: Steady 26.12.1 (2612040512)'));
      expect(files[1].text, contains('Phone: iPhone16,2'));
      expect(files[1].text, contains('Build type: test build'));
      expect(files[1].text, contains('Report: issue'));
    });

    test('every part, zipped, with the log redacted', () {
      const choices = SupportChoices(log: true, settings: true);
      final files = builder.files(
        kind: SupportKind.issue,
        message: 'Sync stopped',
        choices: choices,
        now: _now,
        log: const ['sync failed for alex@example.com', 'newest 142 mg/dL'],
        settings: const AppSettings(unit: GlucoseUnit.mmol),
        sourceName: 'LibreLinkUp',
      );
      expect(files.map((f) => f.name), [
        'message.txt',
        'app.txt',
        'settings.txt',
        'log.txt',
      ]);
      final email = builder.email(
        kind: SupportKind.issue,
        message: 'Sync stopped',
        choices: choices,
        files: files,
        now: _now,
      );
      expect(email.subject, 'Steady issue report, 26.12.1 (2612040512)');
      expect(email.body, contains('Sync stopped'));
      expect(email.body, contains('iOS 18.1 · iPhone16,2'));
      expect(email.attachmentName, 'steady-report-2612040712.zip');
      final zip = _unzip(email.attachment!);
      expect(zip.keys, {
        'steady-report/message.txt',
        'steady-report/app.txt',
        'steady-report/settings.txt',
        'steady-report/log.txt',
      });
      final log = zip['steady-report/log.txt']!;
      expect(log, isNot(contains('alex@example.com')));
      expect(log, isNot(contains('142')));
      final settings = zip['steady-report/settings.txt']!;
      expect(settings, contains('Units: mmol/L'));
      expect(settings, contains('Glucose source: LibreLinkUp'));
    });

    test('a log too big for the cap loses its oldest lines', () {
      final lines = [
        for (var i = 0; i < 4000; i++)
          'line $i ${List.filled(40, 'x$i').join(' ')}',
      ];
      final files = [
        const SupportFile('message.txt', 'hi'),
        SupportFile('log.txt', lines.join('\n')),
      ];
      final full = zipFiles(files, maxBytes: 1 << 30);
      final capped = zipFiles(files, maxBytes: full.length ~/ 3);
      expect(capped.length, lessThanOrEqualTo(full.length ~/ 3));
      final log = _unzip(capped)['steady-report/log.txt']!;
      expect(log, contains('line 3999 '));
      expect(log, isNot(contains('line 0 ')));
    });
  });

  test('the support copy holds no forbidden word', () {
    final all = [
      for (final k in SupportKind.values) ...[
        SupportCopy.title(k),
        SupportCopy.placeholder(k),
      ],
      SupportCopy.messageFooter,
      SupportCopy.deviceDetail,
      SupportCopy.logDetail,
      SupportCopy.settingsDetail,
      SupportCopy.footer(SupportKind.issue),
      SupportCopy.previewIntro('a zip'),
      SupportCopy.sent,
      SupportCopy.opened,
      SupportCopy.fallbackFooter,
    ];
    for (final text in all) {
      expect(findForbiddenWording(text), isEmpty, reason: text);
    }
  });

  group('SupportCubit', () {
    late _Mailer mailer;
    late DiagnosticsLog log;

    SupportCubit cubit(SupportKind kind) => SupportCubit(
      kind: kind,
      device: _device,
      mailer: mailer,
      settings: InMemorySettingsStore(),
      catalog: SourceCatalog([]),
      log: log,
      clock: () => _now,
    );

    setUp(() {
      mailer = _Mailer(MailOutcome.sent);
      log = DiagnosticsLog(clock: () => _now)..add('sync', 'ok');
    });

    test('needs a message before it can send', () async {
      final c = cubit(SupportKind.feedback);
      await c.start();
      expect(c.state.canSend, isFalse);
      await c.send();
      expect(mailer.composed, isEmpty);
      c.setMessage('  ');
      expect(c.state.canSend, isFalse);
      c.setMessage('Hello');
      expect(c.state.canSend, isTrue);
    });

    test('the preview follows the switches', () async {
      final c = cubit(SupportKind.issue)..setMessage('Hi');
      await c.start();
      expect(c.state.files.map((f) => f.name), ['message.txt', 'app.txt']);
      c.setLog(true);
      expect(c.state.files.map((f) => f.name), [
        'message.txt',
        'app.txt',
        'log.txt',
      ]);
      c
        ..setDevice(false)
        ..setSettings(true);
      expect(c.state.files.map((f) => f.name), [
        'message.txt',
        'settings.txt',
        'log.txt',
      ]);
    });

    test('opens the mail sheet with what the preview shows', () async {
      final c = cubit(SupportKind.issue)..setMessage('Blank chart');
      await c.start();
      c.setLog(true);
      await c.send();
      expect(c.state.outcome, MailOutcome.sent);
      expect(c.state.busy, isFalse);
      final email = mailer.composed.single;
      final zip = _unzip(email.attachment!);
      for (final f in c.state.files) {
        expect(zip['steady-report/${f.name}'], f.text);
      }
    });

    test('offers the share sheet when no mail app can take it', () async {
      mailer.outcome = MailOutcome.unavailable;
      final c = cubit(SupportKind.feedback)..setMessage('Idea');
      await c.start();
      await c.send();
      expect(c.state.needsShare, isTrue);
      await c.share();
      expect(mailer.shared.single.subject, startsWith('Steady feedback'));
    });

    test('a failing mail plugin also falls back to sharing', () async {
      mailer.throws = StateError('boom');
      final c = cubit(SupportKind.feedback)..setMessage('Idea');
      await c.start();
      await c.send();
      expect(c.state.needsShare, isTrue);
      expect(log.lines.last.message, contains('could not open email'));
    });

    test('editing after a send clears the outcome', () async {
      final c = cubit(SupportKind.feedback)..setMessage('Idea');
      await c.start();
      await c.send();
      expect(c.state.outcome, MailOutcome.sent);
      // Sent: the form starts over so it is not sent twice.
      expect(c.state.message, isEmpty);
      expect(c.state.canSend, isFalse);
      c.setMessage('Idea 2');
      expect(c.state.outcome, isNull);
    });
  });
}
