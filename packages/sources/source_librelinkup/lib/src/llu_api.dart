import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:steady_core/steady_core.dart';

import 'llu_models.dart';

/// Thrown when LibreLinkUp no longer accepts the session token. The
/// source signs in again with the stored credentials and retries once.
final class LluTokenRejected implements Exception {
  const LluTokenRejected();

  @override
  String toString() => 'LibreLinkUp session expired';
}

/// Who is signed in, as every data request needs it.
@immutable
final class LluAuth {
  const LluAuth({
    required this.region,
    required this.token,
    required this.userId,
  });

  /// Null for the global host.
  final String? region;
  final String token;
  final String userId;
}

/// A response value and the renewed ticket that came with it, if any.
typedef LluResult<T> = ({T value, LluTicket? ticket});

/// The LibreLinkUp follower API over [http.Client]. It holds no state:
/// the source keeps the session and passes it in.
///
/// Error messages are built from status codes and field names only, so a
/// password, token or glucose value never ends up in a log.
final class LluApi {
  LluApi({
    required this.client,
    this.product = 'llu.android',
    this.version = '4.16.0',
    this.timeout = const Duration(seconds: 20),
  });

  final http.Client client;

  /// The app LibreLinkUp thinks it is talking to. The service refuses
  /// versions it considers too old, so [version] tracks a current release.
  final String product;
  final String version;
  final Duration timeout;

  static final _region = RegExp(r'^[a-z0-9]{2,6}$');

  /// The API host for [region], or the global one for null. Only short
  /// lowercase region codes are accepted, so a response cannot point the
  /// app at another host.
  static Uri baseFor(String? region) {
    if (region == null) return Uri.https('api.libreview.io');
    if (!_region.hasMatch(region)) {
      throw const SourceException(
        SourceErrorKind.unavailable,
        'LibreLinkUp sent an unknown region',
      );
    }
    if (region == 'ru') return Uri.https('api.libreview.ru');
    return Uri.https('api-$region.libreview.io');
  }

  /// The `account-id` header: SHA-256 of the user id, in hex.
  static String accountId(String userId) =>
      sha256.convert(utf8.encode(userId)).toString();

  Map<String, String> _headers([LluAuth? auth]) => {
    'accept': 'application/json',
    'content-type': 'application/json',
    'cache-control': 'no-cache',
    'product': product,
    'version': version,
    if (auth != null) 'authorization': 'Bearer ${auth.token}',
    if (auth != null) 'account-id': accountId(auth.userId),
  };

  /// Signs in, following one region redirect. Returns the region the
  /// account lives in with the result.
  ///
  /// Throws [SourceException]: `authFailed` for a wrong email or password,
  /// `rateLimited` when LibreLinkUp has paused sign-ins.
  Future<({String? region, LluLogin login})> login(
    String email,
    String password, {
    String? region,
  }) async {
    var current = region;
    for (var hop = 0; hop < 3; hop++) {
      final body = await _send(
        'POST',
        baseFor(current).replace(path: '/llu/auth/login'),
        body: {'email': email, 'password': password},
        signIn: true,
      );
      final login = parseLogin(body.status, body.data);
      if (login is LluRedirect) {
        if (login.region == current) break;
        baseFor(login.region); // validates
        current = login.region;
        continue;
      }
      return (region: current, login: login);
    }
    throw const SourceException(
      SourceErrorKind.unavailable,
      'LibreLinkUp kept redirecting the sign-in',
    );
  }

  /// Accepts a step such as the terms of use with the step's [token].
  Future<LluLogin> acceptStep(
    String type,
    String token, {
    String? region,
  }) async {
    if (!RegExp(r'^[a-z]{1,16}$').hasMatch(type)) {
      throw const SourceException(
        SourceErrorKind.unavailable,
        'LibreLinkUp asked for an unknown step',
      );
    }
    final body = await _send(
      'POST',
      baseFor(region).replace(path: '/auth/continue/$type'),
      token: token,
      signIn: true,
    );
    return parseLogin(body.status, body.data);
  }

  /// The people this account follows.
  Future<LluResult<List<LluConnection>>> connections(LluAuth auth) async {
    final body = await _send(
      'GET',
      baseFor(auth.region).replace(path: '/llu/connections'),
      auth: auth,
    );
    return (value: parseConnections(body.data), ticket: body.ticket);
  }

  /// The current value and recent history of one person.
  Future<LluResult<LluGraph>> graph(LluAuth auth, String patientId) async {
    final body = await _send(
      'GET',
      baseFor(auth.region).replace(
        path: '/llu/connections/${Uri.encodeComponent(patientId)}/graph',
      ),
      auth: auth,
    );
    return (value: parseGraph(body.data), ticket: body.ticket);
  }

  Future<({int status, Object? data, LluTicket? ticket})> _send(
    String method,
    Uri uri, {
    Map<String, String>? body,
    LluAuth? auth,
    String? token,
    bool signIn = false,
  }) async {
    final headers = _headers(auth);
    if (token != null) headers['authorization'] = 'Bearer $token';
    final http.Response response;
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      response = await http.Response.fromStream(
        await client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw const SourceException(
        SourceErrorKind.network,
        'LibreLinkUp did not answer in time',
      );
    } on SocketException {
      throw const SourceException(
        SourceErrorKind.network,
        'No connection to LibreLinkUp',
      );
    } on http.ClientException {
      throw const SourceException(
        SourceErrorKind.network,
        'No connection to LibreLinkUp',
      );
    }

    final code = response.statusCode;
    if (code == 429) {
      throw const SourceException(
        SourceErrorKind.rateLimited,
        'LibreLinkUp asked to slow down (HTTP 429)',
      );
    }
    if (code == 401 && !signIn) throw const LluTokenRejected();
    if (code >= 500) {
      throw SourceException(
        SourceErrorKind.unavailable,
        'LibreLinkUp is not answering (HTTP $code)',
      );
    }

    Map<String, Object?> json;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) throw const FormatException();
      json = decoded.cast<String, Object?>();
    } on FormatException {
      throw SourceException(
        SourceErrorKind.unavailable,
        'Unexpected LibreLinkUp response (HTTP $code)',
      );
    }
    final status = json['status'];
    final s = status is num ? status.toInt() : -1;
    if (s == 429 || _lockedOut(json)) {
      throw const SourceException(
        SourceErrorKind.rateLimited,
        'LibreLinkUp paused sign-ins for this account',
      );
    }
    if (s == 2 || code == 401) {
      if (!signIn) throw const LluTokenRejected();
      throw const SourceException(
        SourceErrorKind.authFailed,
        'LibreLinkUp did not accept the email or password',
      );
    }
    if (code >= 400 || (s != 0 && s != 4)) {
      throw SourceException(
        SourceErrorKind.unavailable,
        'LibreLinkUp refused the request (HTTP $code, status $s)',
      );
    }
    return (
      status: s,
      data: json['data'],
      ticket: LluTicket.maybe(json['ticket'], 'ticket'),
    );
  }

  static bool _lockedOut(Map<String, Object?> json) {
    final data = json['data'];
    if (data is! Map) return false;
    final inner = data['data'];
    return data['code'] == 60 || (inner is Map && inner['lockout'] != null);
  }
}
