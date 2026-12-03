import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';

/// One license notice as the app ships it: the packages it covers and its
/// full text. In the app these come from Flutter's license registry, which
/// the build fills from every package in the lockfile and the engine, so
/// the list never goes stale.
typedef LicenseNotice = ({List<String> packages, String text});

/// Reads every license notice bundled with the app.
typedef LicenseLoader = Future<List<LicenseNotice>> Function();

/// The kinds of license a notice can be.
enum LicenseKind {
  bsd3('BSD 3-Clause'),
  bsd2('BSD 2-Clause'),
  mit('MIT'),
  apache2('Apache 2.0'),
  isc('ISC'),
  zlib('zlib'),
  mpl2('Mozilla Public 2.0'),
  boost('Boost 1.0'),
  unicode('Unicode'),
  ofl('SIL Open Font'),
  freetype('FreeType'),
  openssl('OpenSSL'),
  lgpl('GNU LGPL'),
  gpl('GNU GPL'),
  publicDomain('Public domain'),
  other('Other');

  const LicenseKind(this.label);

  /// Short name for a row, e.g. "BSD 3-Clause".
  final String label;
}

String _squash(String s) => s.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Which license [text] is, from the wording every copy of it shares.
/// Unknown wording is [LicenseKind.other], never a guess.
LicenseKind classifyLicense(String text) {
  final t = _squash(text);
  bool has(String s) => t.contains(s);
  if (has('apache license') && has('version 2.0')) return LicenseKind.apache2;
  if (has('mozilla public license')) return LicenseKind.mpl2;
  if (has('gnu lesser general public license') ||
      has('gnu library general public license')) {
    return LicenseKind.lgpl;
  }
  if (has('gnu general public license')) return LicenseKind.gpl;
  if (has('boost software license')) return LicenseKind.boost;
  if (has('sil open font license')) return LicenseKind.ofl;
  if (has('freetype project')) return LicenseKind.freetype;
  if (has('openssl license') || has('original ssleay license')) {
    return LicenseKind.openssl;
  }
  if (has('unicode, inc.') && has('without restriction')) {
    return LicenseKind.unicode;
  }
  if (has('redistribution and use in source and binary forms')) {
    return has('neither the name') ||
            has('may be used to endorse or promote') ||
            has('may not be used to endorse or promote')
        ? LicenseKind.bsd3
        : LicenseKind.bsd2;
  }
  if (has('permission is hereby granted, free of charge')) {
    return LicenseKind.mit;
  }
  if (has('permission to use, copy, modify, and/or distribute') ||
      has('isc license')) {
    return LicenseKind.isc;
  }
  if (has("provided 'as-is', without any express or implied warranty") ||
      has('provided "as-is", without any express or implied warranty')) {
    return LicenseKind.zlib;
  }
  if (has('public domain')) return LicenseKind.publicDomain;
  return LicenseKind.other;
}

/// What the build is made of, so the page lists only that: the Dart
/// packages compiled into the app on this platform, and every Dart package
/// the workspace resolves. The build bundles a notice for each resolved
/// package, test and build tools included; a notice for a resolved package
/// that does not ship is left out. Notices for anything else come with the
/// Flutter engine.
typedef ShippedSoftware = ({Set<String> packages, Set<String> resolved});

final _attribution = RegExp(
  r'^(?:portions\s+)?(?:copyright|\(c\)|©)(?!\s*(?:notice|notices|holder|holders|owner|owners|statement|law|and\b|,|\.|$))'
  r'|^all rights reserved\.?$'
  r'|^(?:\w+\s+)?authors?(?:\(s\))?\s*:'
  r'|^(?:contributed|written|originally written|developed) by\b',
  caseSensitive: false,
);
final _decoration = RegExp(r'^[\s*#/;!-]+');

/// Whether [line] names who holds the rights ("Copyright 2020 Someone"),
/// as opposed to the terms of the license.
bool isAttribution(String line) =>
    _attribution.hasMatch(line.replaceFirst(_decoration, '').trim());

/// One license as a component ships it: who holds the rights, once each,
/// and the terms, once. Several notices that differ only in their
/// copyright lines share one.
@immutable
final class LicenseText {
  const LicenseText({
    required this.kind,
    required this.holders,
    required this.terms,
  });

  final LicenseKind kind;

  /// The copyright lines, without repeats, in the order first seen.
  final List<String> holders;

  /// The license terms; empty when the notices are only copyright lines.
  final String terms;
}

/// Merges [notices] (full texts) into one [LicenseText] per distinct set
/// of terms, in the order first seen. Copyright lines are pulled out and
/// listed once; notices that are only copyright lines go together last.
List<LicenseText> mergeNotices(List<String> notices) {
  final order = <String>[];
  final terms = <String, String>{};
  final holders = <String, List<String>>{};
  final kinds = <String, LicenseKind>{};
  for (final notice in notices) {
    final held = <String>[];
    final body = <String>[];
    for (final line in notice.split('\n')) {
      (isAttribution(line) ? held : body).add(line);
    }
    final text = body
        .join('\n')
        .replaceAll(RegExp(r'[ \t]+$', multiLine: true), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    // Same words, whatever the spacing or comment marks around them.
    final key = text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');
    if (!terms.containsKey(key)) {
      order.add(key);
      terms[key] = key.isEmpty ? '' : text;
      holders[key] = [];
      kinds[key] = key.isEmpty ? LicenseKind.other : classifyLicense(notice);
    }
    final list = holders[key]!;
    for (final h in held) {
      final line = h
          .replaceFirst(_decoration, '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (!list.contains(line)) list.add(line);
    }
  }
  order.sort((a, b) => (a.isEmpty ? 1 : 0).compareTo(b.isEmpty ? 1 : 0));
  return [
    for (final k in order)
      LicenseText(kind: kinds[k]!, holders: holders[k]!, terms: terms[k]!),
  ];
}

/// One open-source component and its licenses.
@immutable
final class OpenSourcePackage {
  const OpenSourcePackage({required this.name, required this.licenses});

  final String name;

  /// Each distinct license, terms first seen first.
  final List<LicenseText> licenses;

  /// The license the component is listed under: the first one with
  /// known terms, else Other.
  LicenseKind get kind {
    for (final l in licenses) {
      if (l.kind != LicenseKind.other) return l.kind;
    }
    return LicenseKind.other;
  }

  /// The other known kinds among [licenses], e.g. a font with its own.
  List<LicenseKind> get alsoKinds => {
    for (final l in licenses)
      if (l.kind != LicenseKind.other) l.kind,
  }.where((k) => k != kind).toList();
}

/// Everything the app ships, by name: the Dart packages, and the
/// libraries that come with the Flutter engine.
@immutable
final class OpenSourceCatalog {
  const OpenSourceCatalog({required this.packages, required this.engine});

  /// Groups [notices] by component, keeping only what [shipped] says the
  /// app is made of. A notice that covers several components counts for
  /// each of them.
  factory OpenSourceCatalog.from(
    List<LicenseNotice> notices,
    ShippedSoftware shipped,
  ) {
    final packages = <String, List<String>>{};
    final engine = <String, List<String>>{};
    for (final n in notices) {
      for (final p in n.packages) {
        final name = p.trim();
        if (name.isEmpty) continue;
        final Map<String, List<String>> into;
        if (!shipped.resolved.contains(name)) {
          into = engine;
        } else if (shipped.packages.contains(name)) {
          into = packages;
        } else {
          continue; // A test or build tool: not in the app.
        }
        final list = into[name] ??= [];
        if (!list.contains(n.text)) list.add(n.text);
      }
    }
    List<OpenSourcePackage> build(Map<String, List<String>> texts) => [
      for (final e in texts.entries)
        OpenSourcePackage(name: e.key, licenses: mergeNotices(e.value)),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return OpenSourceCatalog(packages: build(packages), engine: build(engine));
  }

  /// The Dart packages compiled into the app, A to Z.
  final List<OpenSourcePackage> packages;

  /// The libraries that come with the Flutter engine, A to Z.
  final List<OpenSourcePackage> engine;

  OpenSourcePackage? byName(String name) {
    for (final p in packages.followedBy(engine)) {
      if (p.name == name) return p;
    }
    return null;
  }
}

/// Words for the open-source page.
abstract final class OpenSourceCopy {
  static const title = 'Open source';
  static const settingsRow = 'Open-source software';
  static const intro =
      'Steady is free and open source under the MIT license. It is built '
      'with the open-source software below, each shared under its own '
      'license.';
  static const steadyName = 'Steady';
  static const steadyLicense = 'MIT';
  static const steadySource = 'Source code on GitHub';
  static const contentNote =
      'Educational reads cite public-domain sources (CDC, NIDDK).';
  static const packagesHeader = 'Packages';
  static const packagesFooter = 'Every package built into this version.';
  static const engineHeader = 'Flutter';
  static const engineRow = 'Flutter engine';
  static const engineTitle = 'Flutter engine';
  static const engineFooter =
      'The engine that draws the app comes with its own libraries.';
  static const engineIntro =
      'The libraries the Flutter engine is built with, as the Flutter '
      'project lists them.';
  static const failed = 'Licenses could not be read';
  static const failedBody = 'Try again later.';
  static const alsoPrefix = 'Also under';

  /// "68 libraries".
  static String libraries(int n) => n == 1 ? '1 library' : '$n libraries';

  /// "Also under MIT, zlib".
  static String also(List<LicenseKind> kinds) =>
      '$alsoPrefix ${kinds.map((k) => k.label).join(', ')}';
}

/// The open-source page: loading, failed, or the catalog.
@immutable
final class OpenSourceState {
  const OpenSourceState({this.loaded = false, this.catalog});

  final bool loaded;

  /// Null when loading failed.
  final OpenSourceCatalog? catalog;

  bool get failed => loaded && catalog == null;
}

final class OpenSourceCubit extends Cubit<OpenSourceState> {
  OpenSourceCubit({required this.load, required this.shipped})
    : super(const OpenSourceState());

  final LicenseLoader load;
  final ShippedSoftware shipped;

  Future<void> start() async {
    OpenSourceCatalog? catalog;
    try {
      catalog = OpenSourceCatalog.from(await load(), shipped);
    } on Object {
      catalog = null;
    }
    if (!isClosed) emit(OpenSourceState(loaded: true, catalog: catalog));
  }
}
