import 'dart:async';
import 'dart:convert';

import 'package:app/src/models.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

/// A safe, user-facing error without response bodies or credentials.
class SessionFailure implements Exception {
  /// Creates an error suitable for presentation to the user.
  const SessionFailure(this.message);

  /// Safe description of the failed operation.
  final String message;
}

/// Resolves backend routes without silently targeting an arbitrary server.
class BackendAddress {
  /// Accepts the origin provided through BACKEND_BASE_URL.
  const BackendAddress(this.value, {this.allowHttp = kDebugMode});

  static const productionOrigin = 'https://gameoftag.slavetraders.tech';
  final bool allowHttp;

  /// Unvalidated configuration; validated before each use.
  final String value;

  /// Resolves an absolute API path against a valid HTTP(S) origin.
  Uri route(String path) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        (uri.scheme != 'https' && !(allowHttp && uri.scheme == 'http')) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const SessionFailure(
        'The server address is not configured. '
        'Ask the app administrator to configure it.',
      );
    }
    return uri.resolve(path);
  }
}

/// Bootstrap operations available before a SignalR connection exists.
abstract interface class SessionApi {
  /// Creates a new lobby and administrator credential.
  Future<CreatedSession> create();

  /// Exchanges a joining code for pending access.
  Future<JoinedSession> join(String sessionCode);

  /// Exchanges a pending or admin credential and marker ID for player access.
  Future<LinkedPlayer> linkDevice(SessionAccess session, int markerId);

  /// Releases the owned transport resources.
  void close();
}

/// HTTP implementation of the documented session bootstrap endpoints.
class HttpSessionApi implements SessionApi {
  /// Takes ownership of the supplied HTTP client.
  HttpSessionApi({required this.address, required this._client});

  /// Configured API origin.
  final BackendAddress address;
  final http.Client _client;

  @override
  Future<CreatedSession> create() async =>
      _decode(await _post('/api/sessions', {}), CreatedSession.fromJson);

  @override
  Future<JoinedSession> join(String sessionCode) async => _decode(
    await _post('/api/sessions/join', {'sessionCode': sessionCode.trim()}),
    JoinedSession.fromJson,
  );

  @override
  Future<LinkedPlayer> linkDevice(SessionAccess session, int markerId) async =>
      _decode(
        await _post(
          '/api/sessions/${Uri.encodeComponent(session.sessionId)}/device-link',
          {'markerId': markerId},
          session.token,
        ),
        LinkedPlayer.fromJson,
      );

  Future<http.Response> _post(
    String path, [
    Map<String, dynamic>? body,
    String? token,
  ]) async {
    try {
      return await _client
          .post(
            address.route(path),
            headers: {
              'Accept': 'application/json',
              if (body != null) 'Content-Type': 'application/json',
              if (token != null) 'Authorization': 'Bearer $token',
            },
            body: body == null ? null : jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const SessionFailure(
        'The server took too long to respond. Try again.',
      );
    } on http.ClientException {
      throw const SessionFailure(
        'Could not reach the server. Check your connection and try again.',
      );
    }
  }

  T _decode<T>(http.Response response, T Function(Map<String, dynamic>) parse) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SessionFailure(_problemMessage(response));
    }
    try {
      return parse(jsonDecode(response.body) as Map<String, dynamic>);
    } catch (_) {
      throw const SessionFailure(
        'The server returned an unexpected response. Try again later.',
      );
    }
  }

  String _problemMessage(http.Response response) {
    String? code;
    try {
      final problem = jsonDecode(response.body) as Map<String, dynamic>;
      code = problem['code'] as String?;
    } catch (_) {
      // Proxies can return HTML instead of ProblemDetails.
    }
    if (code == 'SESSION_NOT_FOUND') {
      return 'No lobby was found with that code.';
    }
    if (code == 'SESSION_ENDED') {
      return 'This lobby has ended. Ask your host for a new code.';
    }
    final knownMessage = sessionErrorMessage(code);
    if (knownMessage != null) return knownMessage;
    return switch (response.statusCode) {
      400 =>
        'That request was not accepted. Check the lobby code and try again.',
      401 => 'Your session access has expired. Leave and join again.',
      403 => 'You do not have permission to access this lobby.',
      404 => 'The lobby or session service could not be found.',
      409 => 'The lobby has changed. Please try again.',
      429 => 'Too many attempts. Wait a moment before trying again.',
      _ => 'The server could not complete the request. Please try again later.',
    };
  }

  @override
  void close() => _client.close();
}

/// Maps known backend codes to safe messages without displaying raw exceptions.
String? sessionErrorMessage(String? code) => switch (code) {
  'MARKER_NOT_REGISTERED' =>
    'That marker is not registered. Ask your host to register you first.',
  'MARKER_IS_SPAWN_POINT' =>
    'That marker belongs to a spawn point. Enter your player marker ID.',
  'PLAYER_ALREADY_LINKED' => 'This player is already signed in on a device. Ask your host to release the old device link.',
  'MARKER_IN_USE' =>
    'That marker is already assigned. Choose another marker ID.',
  'NICKNAME_TAKEN' => 'That nickname is already used in this lobby.',
  'TEAM_NOT_FOUND' =>
    'That team is no longer available. Refresh the lobby and try again.',
  'PLAYER_NOT_FOUND' => 'That player is no longer in this lobby.',
  'WRONG_PHASE' =>
    'Players can only be registered while the lobby is waiting to start.',
  'INVALID_ARGUMENT' => 'Check the nickname, team, and marker ID. The marker must be in the server’s configured dictionary.',
  'UNAUTHENTICATED' => 'Your session access has expired. Leave and join again.',
  'FORBIDDEN' => 'You do not have permission to do that in this lobby.',
  'SESSION_MISMATCH' =>
    'This credential belongs to a different lobby. Leave and join again.',
  _ => null,
};
