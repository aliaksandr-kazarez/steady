import 'package:bloc/bloc.dart';
import 'package:meta/meta.dart';

/// One license notice as the app ships it: the packages it covers and its
/// full text. In the app these come from Flutter's license registry, which
/// the build fills from every package in the lockfile and the engine, so
/// the list never goes stale.
typedef LicenseNotice = ({List<String> packages, String text});

/// Reads every license notice bundled with the app.
typedef LicenseLoader = Future<List<LicenseNotice>> Function();

/// The kinds of license a notice can be, in the order the label lists
/// them when counts tie.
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

/// One open-source component and the notices that cover it.
@immutable
final class OpenSourcePackage {
  const OpenSourcePackage({
    required this.name,
    required this.kind,
    required this.texts,
  });

  final String name;

  /// The license the component is listed under: the one most of its
  /// notices are, the first one on a tie.
  final LicenseKind kind;

  /// Every notice that names the component, in registry order.
  final List<String> texts;

  /// The other kinds among [texts], e.g. a font with its own license.
  List<LicenseKind> get alsoKinds {
    final kinds = {for (final t in texts) classifyLicense(t)}..remove(kind);
    return kinds.toList();
  }
}

/// One line of the label: a license and how many components use it.
typedef LicenseShare = ({LicenseKind kind, int count});

/// Every open-source component in the app, by name, and the count of each
/// license, for the "nutrition label".
@immutable
final class OpenSourceCatalog {
  const OpenSourceCatalog({required this.packages, required this.shares});

  /// Groups [notices] by component. A notice that covers several
  /// components counts for each of them.
  factory OpenSourceCatalog.from(List<LicenseNotice> notices) {
    final texts = <String, List<String>>{};
    for (final n in notices) {
      for (final p in n.packages) {
        final name = p.trim();
        if (name.isEmpty) continue;
        final list = texts[name] ??= [];
        if (!list.contains(n.text)) list.add(n.text);
      }
    }
    final packages = [
      for (final e in texts.entries)
        OpenSourcePackage(name: e.key, kind: _primary(e.value), texts: e.value),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final counts = <LicenseKind, int>{};
    for (final p in packages) {
      counts[p.kind] = (counts[p.kind] ?? 0) + 1;
    }
    final shares =
        [for (final e in counts.entries) (kind: e.key, count: e.value)]..sort((
          a,
          b,
        ) {
          // Other goes last whatever its count: it is the rest, not a license.
          if (a.kind == LicenseKind.other) return 1;
          if (b.kind == LicenseKind.other) return -1;
          final byCount = b.count.compareTo(a.count);
          return byCount != 0 ? byCount : a.kind.index.compareTo(b.kind.index);
        });
    return OpenSourceCatalog(packages: packages, shares: shares);
  }

  static LicenseKind _primary(List<String> texts) {
    final counts = <LicenseKind, int>{};
    LicenseKind? best;
    for (final t in texts) {
      final k = classifyLicense(t);
      final n = counts[k] = (counts[k] ?? 0) + 1;
      if (best == null || n > counts[best]!) best = k;
    }
    // A component with one known license and some unknown text is listed
    // under the known one.
    if (best == LicenseKind.other) {
      for (final t in texts) {
        final k = classifyLicense(t);
        if (k != LicenseKind.other) return k;
      }
    }
    return best ?? LicenseKind.other;
  }

  final List<OpenSourcePackage> packages;
  final List<LicenseShare> shares;

  int get total => packages.length;

  OpenSourcePackage? byName(String name) {
    for (final p in packages) {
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
      'Steady is free and open source under the MIT license. It is built on '
      'the work of the open-source projects below. Each one is listed with '
      'the license it is shared under.';
  static const labelTitle = 'Open-source facts';
  static const columnLicense = 'License';
  static const columnShare = 'Components · Share';
  static const labelFooter =
      'Counted from the licenses shipped inside this build.';
  static const componentsHeader = 'Components';
  static const steadyName = 'Steady';
  static const steadyLicense = 'MIT';
  static const steadySource = 'Source code on GitHub';
  static const contentNote =
      'Educational reads cite public-domain sources (CDC, NIDDK).';
  static const failed = 'Licenses could not be read';
  static const failedBody = 'Try again later.';
  static const alsoPrefix = 'Also under';

  /// "214 components".
  static String components(int n) => n == 1 ? '1 component' : '$n components';

  /// "8 licenses".
  static String licenses(int n) => n == 1 ? '1 license' : '$n licenses';

  /// Share of all components, rounded, never "0%" for a license in use.
  static String percent(int count, int total) {
    if (total == 0) return '0%';
    final p = (count * 100 / total).round();
    return p == 0 ? '<1%' : '$p%';
  }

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
  OpenSourceCubit({required this.load}) : super(const OpenSourceState());

  final LicenseLoader load;

  Future<void> start() async {
    OpenSourceCatalog? catalog;
    try {
      catalog = OpenSourceCatalog.from(await load());
    } on Object {
      catalog = null;
    }
    if (!isClosed) emit(OpenSourceState(loaded: true, catalog: catalog));
  }
}
