import 'dart:async';

import 'package:app/src/game_connection.dart';
import 'package:app/src/models.dart';
import 'package:app/src/session_api.dart';

class FakeSessionApi implements SessionApi {
  int creates = 0;
  int joins = 0;
  String? joinedCode;
  bool fail = false;
  bool closed = false;
  Completer<CreatedSession>? pendingCreate;
  Completer<LinkedPlayer>? pendingLink;
  int links = 0;
  int? linkedMarker;
  String? linkToken;
  SessionRole? returnedRole;
  bool failLink = false;

  @override
  Future<CreatedSession> create() async {
    creates++;
    if (fail) throw const SessionFailure('Server unavailable. Try again.');
    return pendingCreate?.future ??
        const CreatedSession(
          sessionId: 'session-1',
          sessionCode: 'TAG123',
          joinQrPayload: 'gameoftag://join?code=TAG123',
          adminToken: 'private-admin-token',
        );
  }

  @override
  Future<JoinedSession> join(String sessionCode) async {
    joins++;
    joinedCode = sessionCode;
    if (fail) throw const SessionFailure('No lobby was found with that code.');
    return const JoinedSession(
      sessionId: 'session-1',
      accessToken: 'private-pending-token',
      role: SessionRole.pending,
    );
  }

  @override
  Future<LinkedPlayer> linkDevice(SessionAccess session, int markerId) async {
    links++;
    linkedMarker = markerId;
    linkToken = session.token;
    if (failLink) {
      throw const SessionFailure(
        'That marker is not registered. Ask your host to register you first.',
      );
    }
    return pendingLink?.future ??
        LinkedPlayer(
          success: true,
          playerId: 'player-1',
          nickname: 'Alex',
          teamId: 'blue',
          role:
              returnedRole ??
              (session.isAdmin ? SessionRole.admin : SessionRole.player),
          upgradedToken: 'upgraded-token',
        );
  }

  @override
  void close() => closed = true;
}

class FakeGameConnection implements GameConnection {
  final notifications = StreamController<LobbyEvent>.broadcast(sync: true);
  final calls = <String>[];
  bool started = false;
  bool stopped = false;
  bool failStart = false;
  bool failRead = false;
  int version = 1;
  String sessionId = 'session-1';
  List<Map<String, dynamic>> markers = [];
  List<Map<String, dynamic>> teams = [];
  List<Map<String, dynamic>> players = [];
  Map<String, dynamic>? self;
  Map<String, dynamic> config = {'respawnSeconds': 10};
  List<dynamic> homePowerUps = [];
  List<dynamic> powerUpCatalog = [];
  List<String> enabledPowerUps = [];
  String serverTime = '2026-11-25T10:00:00Z';
  final commands = <(String, List<Object>)>[];
  String phase = 'lobby';
  List<Map<String, dynamic>> scores = [];
  bool acceptShot = true;
  Map<String, dynamic> spawnResult = {'confirmed': true};
  Completer<Map<String, dynamic>>? pendingSpawn;
  bool failCommand = false;
  Completer<void>? pendingCommand;
  Completer<Map<String, dynamic>>? pendingSnapshot;

  @override
  Stream<LobbyEvent> get events => notifications.stream;

  @override
  Future<void> start() async {
    started = true;
    if (failStart) throw StateError('Connection failed');
  }

  @override
  Future<Map<String, dynamic>> invoke(
    String method, [
    List<Object>? arguments,
  ]) async {
    calls.add(method);
    if (failRead) throw StateError('Read failed');
    if (method == 'GetServerTime') {
      return {'serverTime': '2026-12-01T10:00:00Z'};
    }
    if (method == 'ConfirmSpawn' || method == 'ConfirmSpawnWithPowerUp') {
      commands.add((method, arguments!));
      return pendingSpawn?.future ?? spawnResult;
    }
    if (method == 'Fire') {
      commands.add((method, arguments!));
      return {
        'accepted': acceptShot,
        'shotRejectedReason': acceptShot ? null : 'RATE_LIMITED',
      };
    }
    if (method == 'GetGameState') {
      return pendingSnapshot?.future ??
          {
            'sessionId': sessionId,
            'status': phase,
            'score': {'teams': scores},
            'mappingVersion': version,
            'config': config,
            'homePowerUps': homePowerUps,
            'powerUpCatalog': powerUpCatalog,
            'enabledPowerUps': enabledPowerUps,
            'players': players,
            'self': self == null ? null : Map<String, dynamic>.of(self!),
            'serverTime': serverTime,
          };
    }
    return {
      'sessionId': sessionId,
      'version': version,
      'markers': markers,
      'teams': teams,
    };
  }

  @override
  Future<void> command(String method, List<Object> arguments) async {
    commands.add((method, arguments));
    if (failCommand) {
      throw const SessionFailure(
        'That marker is already assigned. Choose another marker ID.',
      );
    }
    await pendingCommand?.future;
    if (method == 'UpdateGameConfig') {
      config = Map<String, dynamic>.from(arguments.single as Map);
    }
    if (method == 'EndGame') phase = 'ended';
    if (method == 'StartGame') phase = 'running';
    if (method == 'RegisterSpawnPoint') {
      markers.add({
        ...arguments.single as Map<String, dynamic>,
        'kind': 'spawn',
        'spawnPointId': 'home-1',
      });
      version++;
    }
    if (method == 'RemoveSpawnPoint') {
      markers.removeWhere((m) => m['spawnPointId'] == arguments.single);
      version++;
    }
    if (method == 'RegisterPlayer') {
      final request = arguments.single as Map<String, dynamic>;
      markers.add({
        ...request,
        'kind': 'player',
        'playerId': 'registered-player',
      });
      version++;
    }
  }

  @override
  Future<void> close() async {
    stopped = true;
  }
}
