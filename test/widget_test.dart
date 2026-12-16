import 'dart:async';

import 'package:app/src/app.dart';
import 'package:app/src/game_connection.dart';
import 'package:app/src/models.dart';
import 'package:app/src/session_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeSessionApi api;
  late FakeGameConnection connection;
  late SessionController controller;

  setUp(() {
    api = FakeSessionApi();
    connection = FakeGameConnection();
    controller = SessionController(
      api: api,
      connectionFactory: (_) => connection,
    );
  });

  tearDown(() async {
    controller.dispose();
    await connection.notifications.close();
  });

  testWidgets('host closes the match and sees the highest scoring team', (
    tester,
  ) async {
    connection.phase = 'running';
    connection.scores = [
      {'teamId': 'blue', 'eliminations': 1},
      {'teamId': 'red', 'eliminations': 3},
    ];
    await controller.create();
    await tester.pumpWidget(TagApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ukončit zápas'));
    await tester.tap(find.text('Ukončit zápas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ukončit'));
    await tester.pumpAndSettle();
    expect(find.text('Konec zápasu'), findsOneWidget);
    expect(find.text('Vítězí red'), findsOneWidget);
    expect(connection.commands.last.$1, 'EndGame');
  });

  test('standings retain equal scores and ignore malformed rows', () {
    expect(
      readStandings({
        'teams': [
          {'teamId': 'b', 'eliminations': 0},
          null,
          {'teamId': 'a', 'eliminations': 0},
        ],
      }),
      [(teamId: 'a', points: 0), (teamId: 'b', points: 0)],
    );
  });

  testWidgets(
    'lobby displays teams and refreshes players after roster changes',
    (tester) async {
      connection.teams = [
        {'teamId': 'blue', 'name': 'Blue Team', 'color': '#1E66F5'},
      ];
      await tester.pumpWidget(TagApp(controller: controller));
      await tester.tap(find.text('Create lobby'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Blue Team'));
      expect(find.text('No players registered yet.'), findsOneWidget);
      connection.markers = [
        {
          'markerId': 12,
          'kind': 'player',
          'playerId': 'p1',
          'nickname': 'Alex',
          'teamId': 'blue',
        },
      ];
      connection.version++;
      connection.notifications.add(LobbyEvent.changed);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Alex'));
      expect(find.text('No players registered yet.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('creator sees lobby code, connection status and can leave', (
    tester,
  ) async {
    await tester.pumpWidget(TagApp(controller: controller));
    expect(find.text('Ochrana soukromí a podmínky hry'), findsOneWidget);
    await tester.tap(find.text('Create lobby'));
    await tester.pumpAndSettle();
    expect(find.text('TAG123'), findsOneWidget);
    expect(find.text('Connected to lobby'), findsOneWidget);
    expect(find.text('Print lobby QR'), findsOneWidget);
    expect(find.text('Start match'), findsOneWidget);
    expect(find.text('private-admin-token'), findsNothing);
    await tester.ensureVisible(find.text('Leave lobby'));
    await tester.tap(find.text('Leave lobby'));
    await tester.pumpAndSettle();
    expect(find.text('Create lobby'), findsOneWidget);
    expect(controller.access, isNull);
  });

  testWidgets('join validates empty code and displays pending identification', (
    tester,
  ) async {
    await tester.pumpWidget(TagApp(controller: controller));
    await tester.tap(find.text('Join by code'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Join lobby'));
    await tester.pump();
    expect(find.text('Enter a lobby code.'), findsOneWidget);
    expect(api.joins, 0);
    await tester.enterText(find.byType(TextFormField), ' TAG123 ');
    await tester.tap(find.text('Join lobby'));
    await tester.pumpAndSettle();
    expect(find.text('Player identification pending'), findsOneWidget);
    expect(connection.started, false);
    expect(find.text('private-pending-token'), findsNothing);
  });

  testWidgets('failed creation can be retried', (tester) async {
    api.fail = true;
    await tester.pumpWidget(TagApp(controller: controller));
    await tester.tap(find.text('Create lobby'));
    await tester.pumpAndSettle();
    expect(find.text('Server unavailable. Try again.'), findsOneWidget);
    api.fail = false;
    await tester.tap(find.text('Create lobby'));
    await tester.pumpAndSettle();
    expect(find.text('Your lobby'), findsOneWidget);
  });

  testWidgets('loading disables duplicate create requests', (tester) async {
    api.pendingCreate = Completer<CreatedSession>();
    await tester.pumpWidget(TagApp(controller: controller));
    await tester.tap(find.text('Create lobby'));
    await tester.pump();
    expect(find.text('Creating your lobby…'), findsOneWidget);
    await tester.tap(find.text('Create lobby'));
    expect(api.creates, 1);
    api.pendingCreate!.completeError(StateError('Failed'));
    await tester.pumpAndSettle();
  });

  testWidgets('linked player sees the automatic respawn countdown', (
    tester,
  ) async {
    connection.phase = 'running';
    connection.markers = [
      {
        'markerId': 12,
        'kind': 'player',
        'playerId': 'player-1',
        'nickname': 'Alex',
        'teamId': 'blue',
      },
    ];
    await controller.join('TAG123');
    await controller.linkDevice('12');
    final now = DateTime.now().toUtc();
    connection.serverTime = now.toIso8601String();
    connection.self = {
      'playerId': 'player-1',
      'status': 'respawning',
      'respawnAt': now.add(const Duration(seconds: 10)).toIso8601String(),
    };
    await controller.refresh();
    await tester.pumpWidget(TagApp(controller: controller));
    await tester.pump();
    await tester.pump();
    expect(find.text('Respawning automatically'), findsOneWidget);
    expect(find.textContaining('Back in'), findsOneWidget);

    connection.self = {'playerId': 'player-1', 'status': 'alive'};
    await controller.refresh();
    await tester.pump();
    expect(find.text('You are alive'), findsOneWidget);
  });

  testWidgets('small screen and large text remain scrollable', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(TagApp(controller: controller));
    await tester.ensureVisible(find.text('Join by code'));
    await tester.tap(find.text('Join by code'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'TAG123');
    await tester.ensureVisible(find.text('Join lobby'));
    await tester.tap(find.text('Join lobby'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Leave lobby'));
    expect(tester.takeException(), isNull);
  });
}
