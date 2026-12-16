import 'dart:async';

import 'package:app/src/game_connection.dart';
import 'package:app/src/models.dart';
import 'package:app/src/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeSessionApi api;
  late FakeGameConnection connection;
  late SessionController controller;
  late int connections;
  late List<String> connectionTokens;

  setUp(() {
    api = FakeSessionApi();
    connection = FakeGameConnection();
    connections = 0;
    connectionTokens = [];
    controller = SessionController(
      api: api,
      connectionFactory: (token) {
        connectionTokens.add(token);
        connections++;
        return connection;
      },
    );
  });

  tearDown(() async {
    controller.dispose();
    await connection.notifications.close();
  });

  test(
    'shot skips teammates and respects the configured target limit',
    () async {
      connection.config = {'friendlyFire': false, 'maxTargetsPerShot': 2};
      connection.markers = [
        for (int i = 1; i <= 4; i++)
          {
            'markerId': i,
            'kind': 'player',
            'playerId': 'target-$i',
            'nickname': 'Player $i',
            'teamId': i == 1 ? 'blue' : 'red',
          },
      ];
      await controller.create();
      await controller.startMatch();
      connection.self = {'playerId': 'player-1', 'status': 'alive'};
      await controller.linkDevice('12');
      final targets = controller.targetsInSight([1, 3, 3, 4, 2]);
      expect(targets.map((target) => target.markerId), [3, 4]);
      expect(await controller.fireAtTargets(targets), 'Hit confirmed');
      expect(
        (connection.commands.last.$2.single as Map)['targets'],
        hasLength(2),
      );
    },
  );

  test(
    'host starts match and linked player receives a confirmed virtual hit',
    () async {
      await controller.create();
      connection.markers = [
        {
          'markerId': 23,
          'kind': 'player',
          'playerId': 'opponent',
          'nickname': 'Opponent',
          'teamId': 'red',
        },
      ];
      connection.version++;
      expect(await controller.startMatch(), isTrue);
      expect(controller.snapshot?.status, 'running');
      expect(controller.canFireAt(controller.mapping!.markers.single), isFalse);
      connection.self = {'playerId': 'player-1', 'status': 'alive'};
      await controller.linkDevice('12');
      final target = controller.mapping!.markers.single;
      expect(await controller.fireAt(target), 'Hit confirmed');
      final shot = connection.commands.last.$2.single as Map;
      expect(shot['sessionId'], controller.access!.sessionId);
      expect(shot['targets'], [
        {
          'playerId': 'opponent',
          'markerIds': [23],
        },
      ]);
      expect(shot['shotId'], isNotEmpty);
      connection.acceptShot = false;
      expect(await controller.fireAt(target), 'Shot rejected: RATE_LIMITED');
    },
  );

  test(
    'pending users never connect to SignalR, even on explicit retry',
    () async {
      await controller.join(' TAG123 ');
      await controller.connect();
      expect(api.joinedCode, 'TAG123');
      expect(controller.access?.isAdmin, false);
      expect(connections, 0);
      expect(controller.snapshot, isNull);
    },
  );

  test('admin loads snapshot then mapping and refreshes stale mapping on reconnect', () async {
    await controller.create();
    expect(connection.calls, ['GetGameState', 'GetMappingTable']);
    expect(controller.connectionStatus, LobbyConnectionStatus.connected);
    connection.notifications.add(LobbyEvent.reconnecting);
    expect(controller.connectionStatus, LobbyConnectionStatus.reconnecting);
    connection.notifications.add(LobbyEvent.reconnected);
    await settle();
    expect(connection.calls.last, 'GetGameState');
    expect(
      connection.calls.where((call) => call == 'GetMappingTable'),
      hasLength(1),
    );
    connection.version = 2;
    connection.notifications.add(LobbyEvent.reconnected);
    await settle();
    expect(controller.mapping?.version, 2);
    expect(
      connection.calls.where((call) => call == 'GetMappingTable'),
      hasLength(2),
    );
  });

  test(
    'player sign-in replaces pending token and then opens the hub',
    () async {
      await controller.join('TAG123');
      await controller.linkDevice(' 12 ');
      expect(api.linkToken, 'private-pending-token');
      expect(api.linkedMarker, 12);
      expect(controller.access?.role, SessionRole.player);
      expect(controller.access?.player?.nickname, 'Alex');
      expect(connectionTokens, ['upgraded-token']);
      expect(controller.connectionStatus, LobbyConnectionStatus.connected);
      await controller.linkDevice('13');
      expect(api.links, 1);
    },
  );

  test(
    'host sign-in preserves admin role and reconnects with upgraded token',
    () async {
      await controller.create();
      await controller.linkDevice('12');
      expect(api.linkToken, 'private-admin-token');
      expect(controller.access?.isAdmin, true);
      expect(controller.access?.player?.playerId, 'player-1');
      expect(connectionTokens, ['private-admin-token', 'upgraded-token']);
      expect(connection.stopped, true);
    },
  );

  test(
    'failed link keeps pending token and allows retry without rejoining',
    () async {
      await controller.join('TAG123');
      api.failLink = true;
      await controller.linkDevice('12');
      expect(controller.access?.role, SessionRole.pending);
      expect(controller.actionError, contains('not registered'));
      expect(connections, 0);
      api.failLink = false;
      await controller.linkDevice('12');
      expect(controller.actionError, isNull);
      expect(api.joins, 1);
      expect(connections, 1);
    },
  );

  test(
    'wrong upgraded role is rejected and invalid marker never sends a request',
    () async {
      await controller.join('TAG123');
      await controller.linkDevice('-1');
      expect(api.links, 0);
      api.returnedRole = SessionRole.admin;
      await controller.linkDevice('12');
      expect(controller.access?.role, SessionRole.pending);
      expect(controller.actionError, contains('unexpected'));
      expect(connections, 0);
    },
  );

  test('leaving during sign-in ignores the late upgraded credential', () async {
    await controller.join('TAG123');
    api.pendingLink = Completer<LinkedPlayer>();
    final linking = controller.linkDevice('12');
    await controller.linkDevice('12');
    expect(api.links, 1);
    controller.leave();
    api.pendingLink!.complete(
      const LinkedPlayer(
        success: true,
        playerId: 'p1',
        nickname: 'Alex',
        teamId: 'blue',
        role: SessionRole.player,
        upgradedToken: 'late',
      ),
    );
    await linking;
    expect(controller.access, isNull);
    expect(connections, 0);
  });

  test(
    'failed player hub connection retries upgraded token without relinking',
    () async {
      await controller.join('TAG123');
      connection.failStart = true;
      await controller.linkDevice('12');
      expect(controller.access?.role, SessionRole.player);
      expect(controller.error, isNotNull);
      connection.failStart = false;
      await controller.connect();
      expect(api.links, 1);
      expect(connectionTokens, ['upgraded-token', 'upgraded-token']);
    },
  );

  test(
    'host registers one marker with trimmed nickname and refreshes roster',
    () async {
      connection.teams = [
        {'teamId': 'blue', 'name': 'Blue Team', 'color': '#0000FF'},
      ];
      await controller.create();
      expect(await controller.registerPlayer(' Alex ', 'blue', '12'), true);
      expect(connection.commands.single.$1, 'RegisterPlayer');
      expect(connection.commands.single.$2, [
        {'nickname': 'Alex', 'teamId': 'blue', 'markerId': 12},
      ]);
      expect(controller.mapping?.markers.single.nickname, 'Alex');
    },
  );

  test('registration errors preserve the lobby and retry succeeds', () async {
    connection.teams = [
      {'teamId': 'blue', 'name': 'Blue Team', 'color': '#0000FF'},
    ];
    await controller.create();
    connection.failCommand = true;
    expect(await controller.registerPlayer('Alex', 'blue', '12'), false);
    expect(controller.actionError, contains('already assigned'));
    expect(controller.access, isNotNull);
    connection.failCommand = false;
    expect(await controller.registerPlayer('Alex', 'blue', '13'), true);
    expect(controller.actionError, isNull);
  });

  test(
    'pending and linked players cannot register players or release devices',
    () async {
      await controller.join('TAG123');
      expect(await controller.registerPlayer('Alex', 'blue', '12'), false);
      await controller.linkDevice('12');
      expect(await controller.registerPlayer('Alex', 'blue', '12'), false);
      expect(await controller.releaseDevice('someone'), false);
      expect(connection.commands, isEmpty);
    },
  );

  test(
    'host release uses UpdatePlayer without changing roster fields',
    () async {
      await controller.create();
      expect(await controller.releaseDevice('player-2'), true);
      expect(connection.commands.single.$1, 'UpdatePlayer');
      expect(connection.commands.single.$2, [
        {
          'playerId': 'player-2',
          'nickname': null,
          'teamId': null,
          'releaseDevice': true,
        },
      ]);
    },
  );

  test(
    'lobby changes refresh server state and failed refresh can be retried',
    () async {
      await controller.create();
      connection.failRead = true;
      connection.notifications.add(LobbyEvent.changed);
      await settle();
      expect(controller.error, contains('refresh'));
      connection.failRead = false;
      connection.version = 3;
      await controller.connect();
      expect(controller.mapping?.version, 3);
      expect(controller.error, isNull);
      expect(api.creates, 1);
    },
  );

  test(
    'connection retry preserves credentials and does not recreate session',
    () async {
      connection.failStart = true;
      await controller.create();
      expect(controller.access?.sessionCode, 'TAG123');
      expect(controller.error, isNotNull);
      connection.failStart = false;
      await controller.connect();
      expect(controller.connectionStatus, LobbyConnectionStatus.connected);
      expect(api.creates, 1);
    },
  );

  test('leave clears state and stops connection', () async {
    await controller.create();
    controller.leave();
    await settle();
    expect(controller.access, isNull);
    expect(controller.snapshot, isNull);
    expect(controller.mapping, isNull);
    expect(connection.stopped, true);
  });

  test(
    'late bootstrap response cannot restore credentials after leaving',
    () async {
      api.pendingCreate = Completer<CreatedSession>();
      final request = controller.create();
      await controller.create();
      expect(api.creates, 1);
      controller.leave();
      api.pendingCreate!.complete(
        const CreatedSession(
          sessionId: 's1',
          sessionCode: 'old',
          joinQrPayload: 'old',
          adminToken: 'old',
        ),
      );
      await request;
      expect(controller.access, isNull);
      expect(connections, 0);
    },
  );

  test('kicked revokes local access', () async {
    await controller.create();
    connection.notifications.add(LobbyEvent.kicked);
    expect(controller.access, isNull);
    expect(controller.error, contains('removed'));
  });

  test('wrong-session hub data is rejected', () async {
    connection.sessionId = 'another-session';
    await controller.create();
    expect(controller.snapshot, isNull);
    expect(controller.error, isNotNull);
  });

  test(
    'starting a match preserves the configured automatic respawn delay',
    () async {
      connection.config = {
        'crosshairSize': 0.12,
        'fireWindowMs': 150,
        'respawnSeconds': 300,
        'matchDurationSeconds': 1800,
        'maxTargetsPerShot': 8,
        'respawnMode': 'timer',
        'spawnProtectionSeconds': 0,
        'eliminationVisibility': 'all',
        'friendlyFire': false,
      };
      await controller.create();
      expect(await controller.startMatch(), isTrue);
      expect(
        connection.commands.map((item) => item.$1),
        isNot(contains('UpdateGameConfig')),
      );
      expect(connection.commands.last.$1, 'StartGame');
      expect(connection.config['respawnSeconds'], 300);
    },
  );

  test(
    'respawning players cannot fire until the server returns them alive',
    () async {
      await controller.create();
      connection.markers = [
        {
          'markerId': 23,
          'kind': 'player',
          'playerId': 'opponent',
          'nickname': 'Opponent',
          'teamId': 'red',
        },
      ];
      connection.version++;
      expect(await controller.startMatch(), isTrue);
      await controller.linkDevice('12');
      final target = controller.mapping!.markers.singleWhere(
        (marker) => marker.markerId == 23,
      );
      connection.serverTime = '2026-11-25T10:00:00Z';
      connection.self = {
        'playerId': 'player-1',
        'status': 'respawning',
        'respawnAt': '2026-11-25T10:00:10Z',
      };
      connection.notifications.add(LobbyEvent.changed);
      await settle();
      expect(controller.selfState?.status, 'respawning');
      expect(controller.respawnSecondsRemaining, inInclusiveRange(9, 10));
      expect(controller.canFireAt(target), isFalse);

      connection.self = {'playerId': 'player-1', 'status': 'alive'};
      connection.notifications.add(LobbyEvent.changed);
      await settle();
      expect(controller.selfState?.status, 'alive');
      expect(controller.canFireAt(target), isTrue);
    },
  );
}
