import 'package:steady_features/steady_features.dart';
import 'package:test/test.dart';

const _mit = '''Copyright (c) 2020 Someone

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software...''';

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

  group('OpenSourceCatalog', () {
    test('lists each component once, A to Z, with its license', () {
      final c = OpenSourceCatalog.from([
        (packages: ['skia', 'Flutter'], text: _bsd3),
        (packages: ['bloc'], text: _mit),
        (packages: ['bloc'], text: _mit), // the same notice twice
        (packages: ['abseil-cpp'], text: _apache),
        (packages: ['  '], text: _mit), // no name
      ]);
      expect(c.packages.map((p) => p.name), [
        'abseil-cpp',
        'bloc',
        'Flutter',
        'skia',
      ]);
      expect(c.total, 4);
      expect(c.byName('bloc')!.kind, LicenseKind.mit);
      expect(c.byName('bloc')!.texts, hasLength(1));
      expect(c.byName('nope'), isNull);
    });

    test('counts components per license, most used first, Other last', () {
      final c = OpenSourceCatalog.from([
        (packages: ['a', 'b', 'c'], text: _bsd3),
        (packages: ['d'], text: 'Custom terms'),
        (packages: ['e'], text: 'Other custom terms'),
        (packages: ['f'], text: _mit),
        (packages: ['g'], text: _apache),
      ]);
      expect(c.shares, [
        (kind: LicenseKind.bsd3, count: 3),
        // A tie keeps the enum order.
        (kind: LicenseKind.mit, count: 1),
        (kind: LicenseKind.apache2, count: 1),
        (kind: LicenseKind.other, count: 2),
      ]);
      expect(c.shares.fold(0, (n, s) => n + s.count), c.total);
    });

    test('a component with several notices takes the most common one', () {
      final c = OpenSourceCatalog.from([
        (packages: ['engine'], text: _bsd3),
        (packages: ['engine'], text: '$_bsd3\nmore'),
        (packages: ['engine'], text: _mit),
        (packages: ['font'], text: 'Unknown words'),
        (packages: ['font'], text: _apache),
      ]);
      final engine = c.byName('engine')!;
      expect(engine.kind, LicenseKind.bsd3);
      expect(engine.alsoKinds, [LicenseKind.mit]);
      // Known beats unknown.
      expect(c.byName('font')!.kind, LicenseKind.apache2);
      expect(c.byName('font')!.alsoKinds, [LicenseKind.other]);
    });

    test('nothing to list', () {
      final c = OpenSourceCatalog.from(const []);
      expect(c.total, 0);
      expect(c.shares, isEmpty);
    });
  });

  group('OpenSourceCopy', () {
    test('counts and shares', () {
      expect(OpenSourceCopy.components(1), '1 component');
      expect(OpenSourceCopy.components(214), '214 components');
      expect(OpenSourceCopy.licenses(1), '1 license');
      expect(OpenSourceCopy.licenses(8), '8 licenses');
      expect(OpenSourceCopy.percent(1, 3), '33%');
      expect(OpenSourceCopy.percent(1, 400), '<1%');
      expect(OpenSourceCopy.percent(0, 0), '0%');
      expect(
        OpenSourceCopy.also([LicenseKind.mit, LicenseKind.zlib]),
        'Also under MIT, zlib',
      );
    });

    test('says nothing about a condition', () {
      for (final s in [OpenSourceCopy.intro, OpenSourceCopy.contentNote]) {
        expect(s.toLowerCase(), isNot(contains('diabet')));
      }
    });
  });

  group('OpenSourceCubit', () {
    test('loads the catalog', () async {
      final c = OpenSourceCubit(
        load: () async => [
          (packages: ['bloc'], text: _mit),
        ],
      );
      expect(c.state.loaded, isFalse);
      await c.start();
      expect(c.state.loaded, isTrue);
      expect(c.state.failed, isFalse);
      expect(c.state.catalog!.total, 1);
      await c.close();
    });

    test('a failing registry shows as failed', () async {
      final c = OpenSourceCubit(load: () async => throw StateError('no'));
      await c.start();
      expect(c.state.failed, isTrue);
      await c.close();
    });
  });
}
