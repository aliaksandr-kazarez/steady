import 'dart:io';

/// Reads a recorded-shape LibreLinkUp response from `test/fixtures`.
/// The shapes follow responses of the real service; ids, names, tokens
/// and values are made up.
String fixture(String name) =>
    File('test/fixtures/$name.json').readAsStringSync();
