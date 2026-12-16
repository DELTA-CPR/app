import 'dart:async';

import 'package:app/src/game_connection.dart';
import 'package:app/src/models.dart';
import 'package:app/src/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeGameConnection connection;
  late SessionController controller;
  setUp(() {
    connection = FakeGameConnection();
    controller = SessionController(
      api: FakeSessionApi(),
      connectionFactory: (_) => connection,
    );
  });
  tearDown(() async {
    controller.dispose();
    await connection.notifications.close();
  });
  Future<void> eliminated() async {
    connection.phase = 'running';
    connection.self = {
      'playerId': 'player-1',
      'teamId': 'blue',
      'status': 'respawning',
      'hitAt': '2026-11-25T10:00:00Z',
      'respawnAt': '2026-11-25T10:00:10Z',
    };
    connection.markers = [
      {'markerId': 2, 'kind': 'player', 'playerId': 'enemy', 'teamId': 'red'},
    ];
    await controller.join('TAG123');
    await controller.linkDevice('1');
  }

  test('pickup configuration parses only valid marker and effect records', () {
    expect(
      readPickupMarkers([
        null,
        {'markerId': '45'},
        {'markerId': 45, 'effectId': 'random'},
      ]),
      [(markerId: 45, effectId: 'random')],
    );
    expect(readEnabledPowerUps(['shield', false]), ['shield']);
  });

  test('powerup catalog handles missing, malformed and repeated entries', () {
    expect(readHomePowerUps(null), isEmpty);
    expect(
      readHomePowerUps([
        5,
        {'id': 'missing-label'},
        {'id': 'shield', 'label': 'Shield'},
        {'id': 'shield', 'label': 'Updated shield'},
      ]),
      [(id: 'shield', label: 'Updated shield')],
    );
  });

  test('starting a home-only match preserves the selected mode', () async {
    await controller.create();
    expect(await controller.setRequiresHome(true), isTrue);
    expect(await controller.startMatch(), isTrue);
    expect(connection.config['respawnMode'], 'qr');
  });

  test(
    'host toggle persists, disables scans, and stays locked in match',
    () async {
      await controller.create();
      expect(await controller.setBaseScanEnabled(false), isTrue);
      expect(controller.baseScanEnabled, isFalse);
      await controller.startMatch();
      expect(connection.config['respawnSeconds'], 10);
      expect(controller.baseScanEnabled, isFalse);
      expect(await controller.setBaseScanEnabled(true), isFalse);
    },
  );

  test('death event disables shooting before snapshot returns', () async {
    await eliminated();
    connection.self!['status'] = 'alive';
    await controller.refresh();
    connection.pendingSnapshot = Completer<Map<String, dynamic>>();
    connection.notifications.add(LobbyEvent.hit);
    expect(controller.isRespawning, isTrue);
    expect(controller.canFireAt(controller.mapping!.markers.single), isFalse);
    connection.pendingSnapshot!.complete({
      'sessionId': 'session-1',
      'status': 'running',
      'mappingVersion': connection.version,
      'config': {},
      'players': [],
      'self': connection.self,
      'serverTime': connection.serverTime,
    });
    await Future<void>.delayed(Duration.zero);
  });

  test('host registers and removes distinct team home markers', () async {
    connection.teams = [
      {'teamId': 'blue', 'name': 'Blue', 'color': '#0000ff'},
    ];
    await controller.create();
    expect(await controller.registerHome('Base', '', '40'), isFalse);
    expect(await controller.registerHome('Base', 'blue', '50'), isFalse);
    expect(await controller.registerHome(' Base ', 'blue', '40'), isTrue);
    expect(connection.commands.last.$1, 'RegisterSpawnPoint');
    expect(connection.commands.last.$2.single, {
      'name': 'Base',
      'teamId': 'blue',
      'markerId': 40,
    });
    expect(await controller.registerHome('Other', 'blue', '40'), isFalse);
    expect(await controller.registerPlayer('Alex', 'blue', '1'), isTrue);
    expect(await controller.registerHome('Other', 'blue', '1'), isFalse);
    expect(await controller.removeHome('home-1'), isTrue);
    expect(
      controller.mapping!.markers.where((m) => m.spawnPointId != null),
      isEmpty,
    );
  });

  test(
    'scan keeps countdown and shooting disabled until server state arrives',
    () async {
      await eliminated();
      final scan = controller.beginHomeScan()!;
      final target = controller.mapping!.markers.single;
      expect(controller.respawnSecondsRemaining, 10);
      connection.pendingSpawn = Completer<Map<String, dynamic>>();
      final pending = controller.confirmHome(40, scan);
      expect(controller.busy, isTrue);
      expect(controller.canFireAt(target), isFalse);
      expect(await controller.confirmHome(40, scan), isFalse);
      expect(
        connection.commands.where((c) => c.$1 == 'ConfirmSpawn'),
        hasLength(1),
      );
      connection.pendingSpawn!.complete({'confirmed': true});
      expect(await pending, isTrue);
      expect(controller.canFireAt(target), isFalse);
      connection.self!['status'] = 'protected';
      await controller.refresh();
      expect(controller.canFireAt(target), isTrue);
    },
  );

  for (final (reason, message) in [
    ('NOT_A_SPAWN_MARKER', 'not a registered home'),
    ('WRONG_TEAM_SPAWN', 'another team'),
    ('SESSION_NOT_ACTIVE', 'match has ended'),
  ]) {
    test('scan rejection $reason is actionable and retryable', () async {
      await eliminated();
      connection.spawnResult = {'confirmed': false, 'reason': reason};
      expect(
        await controller.confirmHome(40, controller.beginHomeScan()!),
        isFalse,
      );
      expect(controller.actionError, contains(message));
      expect(controller.canScanHome, isTrue);
      expect(controller.isRespawning, isTrue);
    });
  }

  test(
    'late scan is ignored after automatic respawn or another elimination',
    () async {
      await eliminated();
      final scan = controller.beginHomeScan()!;
      connection.self!['status'] = 'alive';
      await controller.refresh();
      expect(await controller.confirmHome(40, scan), isFalse);
      connection.self!.addAll({
        'status': 'respawning',
        'hitAt': '2026-11-25T10:00:12Z',
        'respawnAt': '2026-11-25T10:00:22Z',
      });
      await controller.refresh();
      expect(await controller.confirmHome(40, scan), isFalse);
      expect(connection.commands, isEmpty);
    },
  );

  test('missing or unknown server state never enables shooting', () async {
    await eliminated();
    final target = controller.mapping!.markers.single;
    final scan = controller.beginHomeScan()!;
    connection.self = null;
    expect(await controller.confirmHome(40, scan), isTrue);
    expect(controller.canFireAt(target), isFalse);
    connection.self = {'playerId': 'player-1'};
    await controller.refresh();
    expect(controller.canFireAt(target), isFalse);
  });

  test(
    'expired automatic countdown refreshes without submitting a scan',
    () async {
      await eliminated();
      connection.serverTime = '2026-11-25T10:00:11Z';
      await controller.refresh();
      expect(
        await controller.confirmHome(40, controller.beginHomeScan()!),
        isFalse,
      );
      expect(connection.commands, isEmpty);
    },
  );

  test(
    'disconnect and ended match disable scanning; transport errors allow retry',
    () async {
      await eliminated();
      final scan = controller.beginHomeScan()!;
      connection.failRead = true;
      expect(await controller.confirmHome(40, scan), isFalse);
      expect(controller.actionError, contains('connection'));
      connection.failRead = false;
      connection.notifications.add(LobbyEvent.closed);
      expect(await controller.confirmHome(40, scan), isFalse);
      await controller.connect();
      connection.phase = 'ended';
      await controller.refresh();
      expect(controller.canScanHome, isFalse);
    },
  );
}
