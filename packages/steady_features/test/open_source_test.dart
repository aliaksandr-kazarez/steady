import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

const _mitTerms = '''Permission is hereby granted, free of charge, to any person obtaining a copy
of this software...''';

const _mit = 'Copyright (c) 2020 Someone\n\n$_mitTerms';

const _bsd3 = '''Copyright 2014 The Flutter Authors. All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:
    * Neither the name of Google Inc. nor the names of its
      contributors may be used to endorse or promote products derived''';

const _bsd2 =
    '''Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:
1. Redistributions of source code must retain the above copyright notice.''';

const _apache = '''
                                 Apache License
                           Version 2.0, January 2004''';

void main() {
  group('classifyLicense', () {
    test('knows the common licenses by their wording', () {
      expect(classifyLicense(_mit), LicenseKind.mit);
      expect(classifyLicense(_bsd3), LicenseKind.bsd3);
      expect(classifyLicense(_bsd2), LicenseKind.bsd2);
      expect(classifyLicense(_apache), LicenseKind.apache2);
      expect(
        classifyLicense('Mozilla Public License Version 2.0'),
        LicenseKind.mpl2,
      );
      expect(
        classifyLicense(
          'Permission to use, copy, modify, and/or distribute this software',
        ),
        LicenseKind.isc,
      );
      expect(
        classifyLicense(
          "This software is provided 'as-is', without any express or implied "
          'warranty.',
        ),
        LicenseKind.zlib,
      );
      expect(
        classifyLicense('Boost Software License - Version 1.0'),
        LicenseKind.boost,
      );
      expect(
        classifyLicense('SIL OPEN FONT LICENSE Version 1.1'),
        LicenseKind.ofl,
      );
      expect(
        classifyLicense('GNU LESSER GENERAL PUBLIC LICENSE'),
        LicenseKind.lgpl,
      );
      expect(
        classifyLicense('The author places this code in the public domain.'),
        LicenseKind.publicDomain,
      );
    });

    test('ignores line breaks and case', () {
      expect(
        classifyLicense('PERMISSION IS HEREBY\n   GRANTED, FREE OF CHARGE'),
        LicenseKind.mit,
      );
    });

    test('unknown wording is Other, not a guess', () {
      expect(classifyLicense('All rights reserved.'), LicenseKind.other);
      expect(classifyLicense(''), LicenseKind.other);
    });
  });

  group('mergeNotices', () {
    test('notices that differ only in copyright lines show the terms once', () {
      final merged = mergeNotices([
        'Copyright (c) 2009 Red Hat, Inc.\n\n$_mitTerms',
        'Copyright (c) 2011 Google, Inc.\n * Copyright (c) 2009 Red Hat, Inc.\n\n$_mitTerms',
        '  Copyright (c) 2012 Google, Inc.\n\n${_mitTerms.replaceAll(' ', '  ')}',
      ]);
      expect(merged, hasLength(1));
      expect(merged.single.kind, LicenseKind.mit);
      expect(merged.single.holders, [
        'Copyright (c) 2009 Red Hat, Inc.',
        'Copyright (c) 2011 Google, Inc.',
        'Copyright (c) 2012 Google, Inc.',
      ]);
      expect(merged.single.terms, _mitTerms);
    });

    test('keeps license lines that mention copyright in the terms', () {
      final merged = mergeNotices([_bsd2]);
      expect(merged.single.holders, isEmpty);
      expect(merged.single.terms, contains('retain the above copyright'));
    });

    test('copyright-only notices go together, after the terms', () {
      final merged = mergeNotices([
        'Copyright (C) 2003 IBM and others. All Rights Reserved.',
        _bsd3,
        '// Copyright (C) 2016 Unicode, Inc.\nAll rights reserved.',
      ]);
      expect(merged.map((m) => m.kind), [LicenseKind.bsd3, LicenseKind.other]);
      expect(merged.last.terms, isEmpty);
      expect(merged.last.holders, [
        'Copyright (C) 2003 IBM and others. All Rights Reserved.',
        'Copyright (C) 2016 Unicode, Inc.',
        'All rights reserved.',
      ]);
    });

    test('different terms stay apart', () {
      expect(mergeNotices([_mit, _bsd3, _apache]), hasLength(3));
    });
  });

  group('OpenSourceCatalog', () {
    const shipped = (
      packages: {'bloc', 'flutter', 'go_router'},
      resolved: {'bloc', 'flutter', 'go_router', 'mocktail', 'test'},
    );

    test('lists what ships, A to Z, and leaves out tools', () {
      final c = OpenSourceCatalog.from([
        (packages: ['skia', 'flutter'], text: _bsd3),
        (packages: ['bloc'], text: _mit),
        (packages: ['bloc'], text: _mit), // the same notice twice
        (packages: ['abseil-cpp'], text: _apache),
        (packages: ['mocktail', 'test'], text: _mit), // dev only
        (packages: ['  '], text: _mit), // no name
      ], shipped);
      expect(c.packages.map((p) => p.name), ['bloc', 'flutter']);
      expect(c.engine.map((p) => p.name), ['abseil-cpp', 'skia']);
      expect(c.byName('bloc')!.kind, LicenseKind.mit);
      expect(c.byName('bloc')!.licenses, hasLength(1));
      expect(c.byName('skia')!.kind, LicenseKind.bsd3);
      expect(c.byName('mocktail'), isNull);
      expect(c.byName('nope'), isNull);
    });

    test('a component with several licenses lists each once', () {
      final c = OpenSourceCatalog.from([
        (packages: ['skia'], text: 'Copyright 2001 A\n\n$_bsd3'),
        (packages: ['skia'], text: 'Copyright 2002 B\n\n$_bsd3'),
        (packages: ['skia'], text: _mit),
        (packages: ['font'], text: 'Unknown words'),
        (packages: ['font'], text: _apache),
      ], shipped);
      final skia = c.byName('skia')!;
      expect(skia.licenses, hasLength(2));
      expect(skia.kind, LicenseKind.bsd3);
      expect(skia.alsoKinds, [LicenseKind.mit]);
      // Known beats unknown.
      expect(c.byName('font')!.kind, LicenseKind.apache2);
      expect(c.byName('font')!.alsoKinds, isEmpty);
    });

    test('nothing to list', () {
      final c = OpenSourceCatalog.from(const [], shipped);
      expect(c.packages, isEmpty);
      expect(c.engine, isEmpty);
    });
  });

  group('OpenSourceCopy', () {
    test('counts', () {
      expect(OpenSourceCopy.libraries(1), '1 library');
      expect(OpenSourceCopy.libraries(68), '68 libraries');
      expect(
        OpenSourceCopy.also([LicenseKind.mit, LicenseKind.zlib]),
        'Also under MIT, zlib',
      );
    });

    test('says nothing about a condition', () {
      for (final s in [
        OpenSourceCopy.intro,
        OpenSourceCopy.contentNote,
        OpenSourceCopy.engineIntro,
      ]) {
        expect(s.toLowerCase(), isNot(contains('diabet')));
      }
    });
  });

  group('OpenSourceCubit', () {
    const shipped = (packages: {'bloc'}, resolved: {'bloc'});

    test('loads the catalog', () async {
      final c = OpenSourceCubit(
        load: () async => [
          (packages: ['bloc'], text: _mit),
        ],
        shipped: shipped,
      );
      expect(c.state.loaded, isFalse);
      await c.start();
      expect(c.state.loaded, isTrue);
      expect(c.state.failed, isFalse);
      expect(c.state.catalog!.packages, hasLength(1));
      await c.close();
    });

    test('a failing registry shows as failed', () async {
      final c = OpenSourceCubit(
        load: () async => throw StateError('no'),
        shipped: shipped,
      );
      await c.start();
      expect(c.state.failed, isTrue);
      await c.close();
    });
  });
}
