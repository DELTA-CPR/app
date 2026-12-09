import 'dart:async';

import 'package:app/src/session_api.dart';
import 'package:signalr_netcore/signalr_client.dart';

/// Transport notifications consumed by the session controller.
enum LobbyEvent { reconnecting, reconnected, closed, changed, hit, kicked }

/// Narrow transport boundary allowing tests without a live backend.
abstract interface class GameConnection {
  /// Connection lifecycle and lobby invalidation events.
  Stream<LobbyEvent> get events;

  /// Opens the connection after callback registration.
  Future<void> start();

  /// Invokes a parameterless, JSON-returning hub read.
  Future<Map<String, dynamic>> invoke(String method, [List<Object>? arguments]);

  /// Sends an explicit hub command; its result may be void or JSON.
  Future<void> command(String method, List<Object> arguments);

  /// Stops the connection and releases event resources.
  Future<void> close();
}

/// Creates an authenticated administrator or linked-player connection.
typedef GameConnectionFactory = GameConnection Function(String token);

/// SignalR adapter with callbacks installed before the connection starts.
class SignalRGameConnection implements GameConnection {
  /// Builds a connection using an in-memory access-token provider.
  SignalRGameConnection({
    required BackendAddress address,
    required String token,
    String? Function()? playerId,
  }) : _hub = HubConnectionBuilder()
           .withUrl(
             address.route('/hubs/game').toString(),
             options: HttpConnectionOptions(
               accessTokenFactory: () async => token,
             ),
           )
           .withAutomaticReconnect(retryDelays: [0, 1000, 2000, 5000, 10000])
           .build() {
    _hub.onreconnecting(({error}) => _emit(LobbyEvent.reconnecting));
    _hub.onreconnected(({connectionId}) => _emit(LobbyEvent.reconnected));
    _hub.onclose(({error}) => _emit(LobbyEvent.closed));
    for (final event in [
      'RosterUpdated',
      'GameConfigUpdated',
      'GameStarted',
      'GameEnded',
      'ScoreUpdated',
      'PlayerStateChanged',
      'PlayerHit',
      'PlayerRespawned',
    ]) {
      _hub.on(event, (_) => _emit(LobbyEvent.changed));
    }
    _hub.on('PlayerHit', (args) {
      final payload = args?.firstOrNull;
      _emit(
        payload is Map && playerId != null && payload['playerId'] == playerId()
            ? LobbyEvent.hit
            : LobbyEvent.changed,
      );
    });
    _hub.on('Kicked', (_) => _emit(LobbyEvent.kicked));
  }

  final HubConnection _hub;
  final _events = StreamController<LobbyEvent>.broadcast();
  bool _closed = false;

  @override
  Stream<LobbyEvent> get events => _events.stream;

  void _emit(LobbyEvent event) {
    if (!_closed) _events.add(event);
  }

  @override
  Future<void> start() async {
    await _hub.start()?.timeout(const Duration(seconds: 15));
  }

  @override
  Future<Map<String, dynamic>> invoke(
    String method, [
    List<Object>? arguments,
  ]) async {
    final result = await _hub
        .invoke(method, args: arguments)
        .timeout(const Duration(seconds: 15));
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Future<void> command(String method, List<Object> arguments) async {
    try {
      await _hub
          .invoke(method, args: arguments)
          .timeout(const Duration(seconds: 15));
    } catch (failure) {
      final code = RegExp(r'\b[A-Z]+(?:_[A-Z]+)+\b')
          .allMatches(failure.toString())
          .map((match) => sessionErrorMessage(match.group(0)))
          .whereType<String>()
          .firstOrNull;
      throw SessionFailure(
        code ?? 'Could not complete the lobby action. Check the roster before retrying.',
      );
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _hub.stop().timeout(const Duration(seconds: 5));
    } finally {
      await _events.close();
    }
  }
}
