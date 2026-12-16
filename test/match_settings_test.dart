import 'package:app/src/match_settings.dart';
import 'package:app/src/match_rules.dart';
import 'package:app/src/session_controller.dart';
import 'package:app/src/aim.dart';
import 'package:app/detection/player_tracker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  test('rule limits and decimal comma match the API', () {
    for (final field in RuleField.values) {
      expect(field.validate('${field.max}'), isNull);
      expect(field.validate('${field.max + 1}'), isNotNull);
      expect(field.validate('-1'), isNotNull);
      expect(field.validate('NaN'), isNotNull);
      expect(field.validate('') == null, field == RuleField.duration);
    }
    expect(RuleField.size.parse('0,35'), 0.35);
    expect(RuleField.size.validate('0'), isNotNull);
    expect(RuleField.respawn.parse('0'), 0);
    expect(RuleField.duration.validate('9'), isNotNull);
  });
  test('crosshair scales with the short side and orders targets by center', () {
    final now = DateTime.now();
    final players = [
      TrackedPlayer(1, const Rect.fromLTRB(.54, .42, .6, .55), now),
      TrackedPlayer(2, const Rect.fromLTRB(.49, .48, .51, .52), now),
    ];
    final rules = AimRules({
      'crosshairSize': 0.1,
      'fireWindowMs': 400,
      'maxTargetsPerShot': 2,
    });
    expect(rules.window, const Duration(milliseconds: 400));

    expect(rules.candidates(players, const Size(100, 200)), [2, 1]);
    expect(rules.candidates(players, const Size(200, 100)), [2]);
  });
  testWidgets('host validates and saves rules without losing base settings', (
    tester,
  ) async {
    final connection = FakeGameConnection()
      ..config = {
        'allowBaseScanRespawn': false,
        'respawnMode': 'timer',
        'matchDurationSeconds': 1800,
        'respawnSeconds': 10,
      };
    final controller = SessionController(
      api: FakeSessionApi(),
      connectionFactory: (_) => connection,
    );
    addTearDown(() async {
      controller.dispose();
      await connection.notifications.close();
    });
    await controller.create();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: MatchSettingsButton(controller: controller)),
      ),
    );
    await tester.tap(find.text('Match settings'));
    await tester.pumpAndSettle();
    Future<void> enter(RuleField field, String text) async {
      final input = find.byKey(ValueKey(field));
      await tester.ensureVisible(input);
      await tester.enterText(input, text);
      await tester.pumpAndSettle();
    }

    await enter(RuleField.duration, '9');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('whole number'), findsOneWidget);
    expect(connection.commands, isEmpty);
    await enter(RuleField.duration, '');
    await enter(RuleField.respawn, '22');
    await enter(RuleField.size, '0,25');
    await tester.ensureVisible(find.text('Friendly fire'));
    await tester.tap(find.text('Friendly fire'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsNothing);
    expect(connection.config['friendlyFire'], true);
    expect(connection.config['crosshairSize'], .25);
    expect(connection.config['allowBaseScanRespawn'], false);
    expect(connection.config['matchDurationSeconds'], isNull);
    expect(connection.config['respawnMode'], 'timer');
    expect(controller.automaticDelay, 22);
    await controller.startMatch();
    expect(connection.config['respawnSeconds'], 22);
    expect(await controller.saveMatchSettings(connection.config), false);
  });
}
