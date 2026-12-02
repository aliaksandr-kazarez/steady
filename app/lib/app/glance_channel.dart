import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:steady_core/steady_core.dart';

/// Hands each [GlanceSnapshot] to the native side over `steady/glance`,
/// as the JSON of [GlanceSnapshot.toJson].
///
/// iOS keeps it in the App Group shared with the widget extension and
/// reloads the widgets (`AppDelegate.swift`); Android keeps it in the
/// widget's preferences and redraws it (`GlanceWidgetProvider.kt`).
final class ChannelGlancePublisher implements GlancePublisher {
  const ChannelGlancePublisher([this.channel = glanceChannel]);

  static const glanceChannel = MethodChannel('steady/glance');

  final MethodChannel channel;

  @override
  Future<void> publish(GlanceSnapshot snapshot) =>
      channel.invokeMethod<void>('publish', jsonEncode(snapshot.toJson()));
}
