import 'dart:async';

import 'package:uuid/uuid.dart';

import 'package:app/src/game_connection.dart';
import 'package:app/src/models.dart';
import 'package:app/src/session_api.dart';
import 'package:app/src/validation.dart';
import 'package:flutter/foundation.dart';

/// Connection states visible in the administrator lobby.
enum LobbyConnectionStatus {
  disconnected,
  connecting,
  syncing,
  connected,
  reconnecting,
}

/// Owns ephemeral credentials and coordinates bootstrap and lobby recovery.
class SessionController extends ChangeNotifier {
  /// Owns the API and all connections produced by the factory.
  SessionController({required this._api, required this._connectionFactory});

  final SessionApi _api;
  final GameConnectionFactory _connectionFactory;
  GameConnection? _connection;
  StreamSubscription<LobbyEvent>? _subscription;
  int _generation = 0;
  int _syncRevision = 0;
  bool _disposed = false;

  /// Current ephemeral session credential, or null before joining.
  SessionAccess? access;

  /// Last successfully synchronized state; may be stale while offline.
  GameSnapshot? snapshot;

  /// Highest successfully synchronized mapping revision.
  MappingTable? mapping;

  /// Prevents duplicate bootstrap or manual connection attempts.
  bool busy = false;

  /// Safe error text for the active screen.
  String? error;

  /// Error for a submitted registration, device link, or release action.
  String? actionError;

  /// Whether a host can change the roster in the current server phase.
  bool get canRegister =>
      access?.isAdmin == true &&
      !busy &&
      connectionStatus == LobbyConnectionStatus.connected &&
      snapshot?.status == 'lobby';

  /// Current administrator connection and synchronization state.
  LobbyConnectionStatus connectionStatus = LobbyConnectionStatus.disconnected;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  bool _current(int generation) => !_disposed && generation == _generation;

  /// Creates an admin credential and connects only after bootstrap succeeds.
  Future<void> create() => _bootstrap(() async {
    final result = await _api.create();
    return SessionAccess(
      sessionId: result.sessionId,
      sessionCode: result.sessionCode,
      token: result.adminToken,
      role: SessionRole.admin,
      joinQrPayload: result.joinQrPayload,
    );
  });

  /// Joins with a pending credential, which must never open the hub.
  Future<void> join(String code) async {
    final validation = validateSessionCode(code);
    if (validation != null) {
      error = validation;
      _notify();
      return;
    }
    await _bootstrap(() async {
      final result = await _api.join(code.trim());
      return SessionAccess(
        sessionId: result.sessionId,
        sessionCode: code.trim(),
        token: result.accessToken,
        role: result.role,
      );
    });
  }

  Future<void> _bootstrap(Future<SessionAccess> Function() request) async {
    if (busy || access != null || _disposed) return;
    final generation = ++_generation;
    busy = true;
    error = null;
    _notify();
    try {
      final result = await request();
      if (_current(generation)) access = result;
    } catch (failure) {
      if (_current(generation)) error = _message(failure);
    } finally {
      if (_current(generation)) {
        busy = false;
        _notify();
      }
    }
    if (_current(generation) && access?.canConnect == true) await connect();
  }

  /// Signs in a registered player using a manually entered marker ID.
  Future<void> linkDevice(String markerText) async {
    final session = access;
    if (session == null || session.player != null || busy || _disposed) return;
    actionError = validateMarkerId(markerText);
    if (actionError != null) {
      _notify();
      return;
    }
    var generation = _generation;
    var linked = false;
    busy = true;
    _notify();
    try {
      final player = await _api.linkDevice(
        session,
        int.parse(markerText.trim()),
      );
      if (!_current(generation)) return;
      _validateLink(session, player);
      generation = ++_generation;
      _syncRevision++;
      await _disconnect();
      if (!_current(generation)) return;
      access = SessionAccess(
        sessionId: session.sessionId,
        sessionCode: session.sessionCode,
        token: player.upgradedToken,
        role: player.role,
        player: player,
        joinQrPayload: session.joinQrPayload,
      );
      snapshot = null;
      mapping = null;
      linked = true;
    } catch (failure) {
      if (_current(generation)) actionError = _message(failure);
    } finally {
      if (_current(generation)) {
        busy = false;
        _notify();
      }
    }
    if (linked && _current(generation)) await connect();
  }

  void _validateLink(SessionAccess session, LinkedPlayer player) {
    final expectedRole = session.isAdmin
        ? SessionRole.admin
        : SessionRole.player;
    if (!player.success ||
        player.role != expectedRole ||
        player.upgradedToken.isEmpty ||
        player.playerId.isEmpty) {
      throw const SessionFailure(
        'The server returned an unexpected player credential. Ask your host to release the device link before trying again.',
      );
    }
  }

  /// Registers a player using one marker, then refreshes the shared roster.
  Future<bool> registerPlayer(
    String nickname,
    String teamId,
    String markerText,
  ) async {
    if (!canRegister) return false;
    actionError = validateNickname(nickname) ?? validateMarkerId(markerText);
    if (mapping?.teams.any((team) => team.teamId == teamId) != true) {
      actionError = 'Choose a team from the current lobby.';
    }
    if (actionError != null) {
      _notify();
      return false;
    }
    final request = PlayerRegistrationRequest(
      nickname: nickname.trim(),
      teamId: teamId,
      markerId: int.parse(markerText.trim()),
    );
    return _lobbyCommand('RegisterPlayer', [request.toJson()]);
  }

  Future<bool> startMatch() async =>
      canRegister && await _lobbyCommand('StartGame', []);

  bool get canEndMatch =>
      access?.isAdmin == true &&
      !busy &&
      connectionStatus == LobbyConnectionStatus.connected &&
      snapshot?.status == 'running';

  Future<bool> endMatch() async =>
      canEndMatch && await _lobbyCommand('EndGame', []);

  bool canFireAt(MarkerMapping target) =>
      !busy &&
      connectionStatus == LobbyConnectionStatus.connected &&
      snapshot?.status == 'running' &&
      access?.player != null &&
      target.kind == MarkerKind.player &&
      target.playerId != null &&
      target.playerId != access!.player!.playerId &&
      mapping?.markers.contains(target) == true;

  Future<String?> fireAt(MarkerMapping target) async {
    final connection = _connection;
    if (connection == null || !canFireAt(target)) return null;
    final generation = _generation;
    final sessionId = access!.sessionId;
    busy = true;
    actionError = null;
    _notify();
    try {
      final time = await connection.invoke('GetServerTime');
      if (!_current(generation)) return null;
      final timestamp = DateTime.parse(time['serverTime'] as String).toUtc();
      final result = await connection.invoke('Fire', [
        {
          'sessionId': sessionId,
          'shotId': const Uuid().v4(),
          'timestamp': timestamp.toIso8601String(),
          'targets': [
            {
              'playerId': target.playerId,
              'markerIds': [target.markerId],
            },
          ],
        },
      ]);
      if (!_current(generation)) return null;
      if (result['accepted'] == true) return 'Hit confirmed';
      final targets = result['targets'];
      final first = targets is List ? targets.firstOrNull : null;
      final reason =
          result['shotRejectedReason'] ??
          (first is Map ? first['reason'] : null);
      return 'Shot rejected: ${reason ?? 'unknown reason'}';
    } catch (failure) {
      if (_current(generation)) actionError = _message(failure);
      return null;
    } finally {
      if (_current(generation)) {
        busy = false;
        _notify();
      }
    }
  }

  /// Allows a registered player to sign in again after losing their old device.
  Future<bool> releaseDevice(String playerId) async {
    if (!canRegister || playerId == access?.player?.playerId) return false;
    return _lobbyCommand('UpdatePlayer', [
      {
        'playerId': playerId,
        'nickname': null,
        'teamId': null,
        'releaseDevice': true,
      },
    ]);
  }

  Future<bool> _lobbyCommand(String method, List<Object> arguments) async {
    final connection = _connection;
    if (connection == null) return false;
    final generation = _generation;
    busy = true;
    actionError = null;
    _notify();
    try {
      await connection.command(method, arguments);
      if (!_current(generation)) return false;
      await _synchronize(generation);
      return _current(generation);
    } catch (failure) {
      if (_current(generation)) actionError = _message(failure);
      return false;
    } finally {
      if (_current(generation)) {
        busy = false;
        _notify();
      }
    }
  }

  /// Retries a failed hub connection without creating a second lobby.
  Future<void> connect() async {
    final session = access;
    if (session == null || !session.canConnect || busy || _disposed) return;
    final generation = _generation;
    _syncRevision++;
    busy = true;
    error = null;
    connectionStatus = LobbyConnectionStatus.connecting;
    _notify();
    try {
      await _disconnect();
      if (!_current(generation)) return;
      final connection = _connectionFactory(session.token);
      _connection = connection;
      _subscription = connection.events.listen(
        (event) => _onEvent(event, generation),
      );
      await connection.start();
      if (_current(generation)) await _synchronize(generation);
    } catch (failure) {
      if (_current(generation)) {
        error = 'Could not connect to the lobby. Check your connection or rejoin if your access has expired.';
        connectionStatus = LobbyConnectionStatus.disconnected;
        await _disconnect();
      }
    } finally {
      if (_current(generation)) {
        busy = false;
        _notify();
      }
    }
  }

  void _onEvent(LobbyEvent event, int generation) {
    if (!_current(generation)) return;
    switch (event) {
      case LobbyEvent.reconnected:
      case LobbyEvent.changed:
        unawaited(_synchronize(generation));
      case LobbyEvent.reconnecting:
        _syncRevision++;
        connectionStatus = LobbyConnectionStatus.reconnecting;
      case LobbyEvent.closed:
        _syncRevision++;
        connectionStatus = LobbyConnectionStatus.disconnected;
        error = 'Connection lost. Retry to reconnect to the lobby.';
      case LobbyEvent.kicked:
        leave();
        error = 'Your lobby access was removed. Join again to continue.';
    }
    _notify();
  }

  Future<void> _synchronize(int generation) async {
    final connection = _connection;
    if (connection == null || !_current(generation)) return;
    final revision = ++_syncRevision;
    connectionStatus = LobbyConnectionStatus.syncing;
    _notify();
    try {
      final state = GameSnapshot.fromJson(
        await connection.invoke('GetGameState'),
      );
      MappingTable? table = mapping;
      if (table == null || table.version != state.mappingVersion) {
        table = MappingTable.fromJson(
          await connection.invoke('GetMappingTable'),
        );
      }
      if (state.sessionId != access?.sessionId ||
          table.sessionId != state.sessionId ||
          table.version < state.mappingVersion) {
        throw const SessionFailure(
          'The lobby data is inconsistent. Retry to refresh it.',
        );
      }
      if (!_current(generation) || revision != _syncRevision) return;
      snapshot = state;
      if (mapping == null || table.version >= mapping!.version) mapping = table;
      connectionStatus = LobbyConnectionStatus.connected;
      error = null;
    } catch (failure) {
      if (!_current(generation) || revision != _syncRevision) return;
      connectionStatus = LobbyConnectionStatus.disconnected;
      error = 'Could not refresh the lobby. Retry to get the latest state.';
    }
    _notify();
  }

  /// Removes all local credentials immediately, even if stopping the hub fails.
  void leave() {
    _generation++;
    _syncRevision++;
    access = null;
    snapshot = null;
    mapping = null;
    error = null;
    actionError = null;
    busy = false;
    connectionStatus = LobbyConnectionStatus.disconnected;
    unawaited(_disconnect());
    _notify();
  }

  Future<void> _disconnect() async {
    final subscription = _subscription;
    final connection = _connection;
    _subscription = null;
    _connection = null;
    await subscription?.cancel();
    try {
      await connection?.close();
    } catch (_) {
      // A dead transport must not prevent clearing local credentials.
    }
  }

  String _message(Object failure) => failure is SessionFailure
      ? failure.message
      : 'Could not complete the request. Please try again.';

  @override
  void dispose() {
    _disposed = true;
    leave();
    _api.close();
    super.dispose();
  }
}
