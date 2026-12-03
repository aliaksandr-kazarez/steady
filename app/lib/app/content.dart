import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:steady_core/steady_core.dart';
import 'package:steady_data/steady_data.dart';
import 'package:url_launcher/url_launcher.dart';

import 'file_key_value_store.dart';

/// Where the bundled content lives in the asset bundle. The file is the
/// repository's `content/snacks.json`, declared as an asset of the
/// `steady_content` package in `content/pubspec.yaml`.
const snacksAsset = 'packages/steady_content/snacks.json';

/// The Learn snacks shipped with the app, read from the asset bundle on
/// first use.
///
/// Read as bytes and decoded here: the repository keeps the parsed reads
/// itself, so the bundle's own string cache (which outlives the app's
/// dependencies) is not needed.
ContentRepository bundledContent() => JsonContentRepository(loadBundledSnacks);

/// The bundled `snacks.json` as text.
Future<String> loadBundledSnacks() async =>
    utf8.decode(Uint8List.sublistView(await rootBundle.load(snacksAsset)));

/// The Learn reads in the real app: newer signed reads from the project's
/// site once fetched (see [ContentUpdater]), else the bundled ones. The
/// last good download is kept in [cacheFile].
UpdatableContentRepository updatableContent(
  File cacheFile, {
  void Function(String)? log,
}) => UpdatableContentRepository(
  bundled: loadBundledSnacks,
  cache: FileKeyValueStore(cacheFile),
  verifier: ContentVerifier(contentSigners),
  log: log,
);

/// Opens a link; returns whether it opened.
typedef UrlOpener = Future<bool> Function(Uri url);

/// The real [UrlOpener]: the system browser.
Future<bool> openInBrowser(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);
