import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady/app/background_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const codec = StandardMethodCodec();

  Future<ByteData?> send(String method) {
    final reply = Completer<ByteData?>();
    messenger.handlePlatformMessage(
      backgroundChannel.name,
      codec.encodeMethodCall(MethodCall(method)),
      reply.complete,
    );
    return reply.future;
  }

  tearDown(() => backgroundChannel.setMethodCallHandler(null));

  test('a wake-up runs the refresh and answers when it is done', () async {
    var runs = 0;
    answerBackgroundRefresh(() async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      runs++;
    });

    final reply = await send('refresh');

    expect(runs, 1);
    expect(codec.decodeEnvelope(reply!), isNull);
  });

  test('other calls are not answered as a refresh', () async {
    var runs = 0;
    answerBackgroundRefresh(() async => runs++);

    final reply = await send('something');

    expect(runs, 0);
    expect(reply, isNull);
  });

  test('done is sent without a native side', () async {
    await reportBackgroundDone();
  });
}
