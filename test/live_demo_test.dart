import 'package:app/src/game_connection.dart';
import 'package:app/src/session_api.dart';
import 'package:app/src/session_controller.dart';
import 'package:app/src/validation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  const origin = String.fromEnvironment('DEMO_TEST_ORIGIN');
  test(
    'two clients create, join, link, start and score through the real API',
    () async {
      const address = BackendAddress(origin);
      SessionController client() => SessionController(
        api: HttpSessionApi(address: address, client: http.Client()),
        connectionFactory: (token) =>
            SignalRGameConnection(address: address, token: token),
      );
      final host = client();
      final guest = client();
      addTearDown(host.dispose);
      addTearDown(guest.dispose);
      await host.create();
      expect(host.canRegister, isTrue, reason: host.error);
      expect(await host.registerPlayer('Host', 'blue', '0'), isTrue);
      expect(await host.registerPlayer('Guest', 'red', '49'), isTrue);
      await guest.join(lobbyCodeFromQr(host.access!.joinQrPayload)!);
      await guest.linkDevice('49');
      expect(
        guest.access?.player?.nickname,
        'Guest',
        reason: guest.actionError,
      );
      await host.linkDevice('0');
      expect(host.access?.player?.nickname, 'Host', reason: host.actionError);
      expect(await host.startMatch(), isTrue, reason: host.actionError);
      final target = host.mapping!.markers.singleWhere(
        (entry) => entry.markerId == 49,
      );
      expect(
        await host.fireAt(target),
        'Hit confirmed',
        reason: host.actionError,
      );
    },
    skip: origin.isEmpty
        ? 'Set DEMO_TEST_ORIGIN to an isolated demo API.'
        : false,
  );
}
