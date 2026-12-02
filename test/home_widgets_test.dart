import 'package:app/src/code_cards.dart';
import 'package:app/src/home_roster.dart';
import 'package:app/src/player_forms.dart';
import 'package:app/src/player_status.dart';
import 'package:app/src/session_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  late FakeGameConnection connection;
  late SessionController controller;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    connection = FakeGameConnection();
    controller = SessionController(
      api: FakeSessionApi(),
      connectionFactory: (_) => connection,
    );
  });
  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    controller.dispose();
    await connection.notifications.close();
  });

  testWidgets(
    'home form requires team, registers, and offers print and remove',
    (tester) async {
      connection.teams = [
        {'teamId': 'blue', 'name': 'Blue', 'color': '#0000ff'},
      ];
      await controller.create();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => SingleChildScrollView(
                child: Column(
                  children: [
                    HomeRegistrationForm(controller: controller),
                    HomeRoster(controller: controller),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Home name'),
        'Blue base',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Marker ID'),
        '40',
      );
      await tester.tap(find.text('Register home'));
      await tester.pump();
      expect(find.text('Choose a team.'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blue').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Register home'));
      await tester.pumpAndSettle();
      expect(find.text('Blue base'), findsOneWidget);
      expect(find.byTooltip('Print home marker'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Remove home'));
      await tester.tap(find.byTooltip('Remove home'));
      await tester.pumpAndSettle();
      expect(find.text('Blue base'), findsNothing);
    },
  );

  testWidgets(
    'respawn card keeps countdown with scan, shows error, then server success',
    (tester) async {
      connection.phase = 'running';
      connection.self = {
        'playerId': 'player-1',
        'status': 'respawning',
        'respawnAt': '2026-11-25T10:00:10Z',
      };
      await controller.join('TAG123');
      await controller.linkDevice('1');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => PlayerStatusCard(controller: controller),
            ),
          ),
        ),
      );
      expect(find.text('Scan home to respawn'), findsOneWidget);
      expect(find.text('Back in 10 seconds.'), findsOneWidget);
      var scanner = tester.widget<ScanMarkerButton>(
        find.byType(ScanMarkerButton),
      );
      scanner.onScanStarted!();
      connection.spawnResult = {
        'confirmed': false,
        'reason': 'WRONG_TEAM_SPAWN',
      };
      scanner.onRead!(41);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('another team'), findsOneWidget);
      scanner = tester.widget<ScanMarkerButton>(find.byType(ScanMarkerButton));
      scanner.onScanStarted!();
      connection.spawnResult = {'confirmed': true};
      connection.self!['status'] = 'protected';
      scanner.onRead!(40);
      await tester.pump();
      await tester.pump();
      expect(find.text('Protected'), findsOneWidget);
      expect(find.text('Scan home to respawn'), findsNothing);
    },
  );
}
