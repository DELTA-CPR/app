import 'dart:convert';

import 'package:app/src/models.dart';
import 'package:app/src/session_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('store builds require HTTPS for game and session endpoints', () {
    const insecure = BackendAddress('http://game.example', allowHttp: false);
    for (final path in ['/api/sessions', '/hubs/game']) {
      expect(() => insecure.route(path), throwsA(isA<SessionFailure>()));
      expect(
        const BackendAddress(
          'https://game.example',
          allowHttp: false,
        ).route(path).scheme,
        'https',
      );
    }
  });

  const address = BackendAddress('https://tag.example');

  test(
    'create uses documented route without inventing request fields',
    () async {
      final api = HttpSessionApi(
        address: address,
        client: MockClient((request) async {
          expect(request.method, 'POST');
          expect(request.url.path, '/api/sessions');
          expect(jsonDecode(request.body), <String, dynamic>{});
          expect(request.headers['Content-Type'], 'application/json');
          expect(request.headers.containsKey('Authorization'), isFalse);
          return http.Response(
            jsonEncode({
              'sessionId': 's1',
              'sessionCode': 'ABCD',
              'joinQrPayload': 'join:ABCD',
              'adminToken': 'secret',
            }),
            201,
          );
        }),
      );
      addTearDown(api.close);
      final result = await api.create();
      expect(result.sessionCode, 'ABCD');
      expect(result.adminToken, 'secret');
      expect(result.joinQrPayload, 'join:ABCD');
    },
  );

  test(
    'join sends only trimmed camelCase sessionCode and parses pending token',
    () async {
      final api = HttpSessionApi(
        address: address,
        client: MockClient((request) async {
          expect(request.url.path, '/api/sessions/join');
          expect(jsonDecode(request.body), {'sessionCode': 'Ab123'});
          expect(request.headers['Content-Type'], 'application/json');
          return http.Response(
            '{"sessionId":"s1","accessToken":"pending","role":"pending"}',
            200,
          );
        }),
      );
      addTearDown(api.close);
      final joined = await api.join(' Ab123 ');
      expect(joined.accessToken, 'pending');
      expect(joined.role, SessionRole.pending);
    },
  );

  test(
    'ProblemDetails code produces a readable error without raw details',
    () async {
      final api = HttpSessionApi(
        address: address,
        client: MockClient(
          (_) async => http.Response(
            '{"code":"SESSION_NOT_FOUND","detail":"internal secret"}',
            404,
          ),
        ),
      );
      addTearDown(api.close);
      await expectLater(
        api.join('missing'),
        throwsA(
          isA<SessionFailure>().having(
            (error) => error.message,
            'message',
            'No lobby was found with that code.',
          ),
        ),
      );
    },
  );

  for (final response in [
    http.Response('<html>proxy error</html>', 502),
    http.Response('{"sessionId":42}', 200),
  ]) {
    test(
      'handles invalid response with status ${response.statusCode}',
      () async {
        final api = HttpSessionApi(
          address: address,
          client: MockClient((_) async => response),
        );
        addTearDown(api.close);
        await expectLater(api.create(), throwsA(isA<SessionFailure>()));
      },
    );
  }

  test('network failures do not expose transport diagnostics', () async {
    final api = HttpSessionApi(
      address: address,
      client: MockClient((_) async {
        throw http.ClientException('private transport diagnostics');
      }),
    );
    addTearDown(api.close);
    await expectLater(
      api.create(),
      throwsA(
        isA<SessionFailure>().having(
          (error) => error.message,
          'message',
          contains('Could not reach'),
        ),
      ),
    );
  });

  test('ended session error explains that a new code is needed', () async {
    final api = HttpSessionApi(
      address: address,
      client: MockClient(
        (_) async => http.Response('{"code":"SESSION_ENDED"}', 409),
      ),
    );
    addTearDown(api.close);
    await expectLater(
      api.join('ENDED'),
      throwsA(
        isA<SessionFailure>().having(
          (error) => error.message,
          'message',
          contains('has ended'),
        ),
      ),
    );
  });

  test('unknown role fails instead of granting live lobby access', () async {
    final api = HttpSessionApi(
      address: address,
      client: MockClient(
        (_) async => http.Response(
          '{"sessionId":"s1","accessToken":"token","role":"owner"}',
          200,
        ),
      ),
    );
    addTearDown(api.close);
    await expectLater(api.join('ABCD'), throwsA(isA<SessionFailure>()));
  });

  test('mapping parses the implemented single-marker player contract', () {
    final mapping = MappingTable.fromJson({
      'sessionId': 's1',
      'version': 2,
      'teams': [
        {'teamId': 'blue', 'name': 'Blue Team', 'color': '#1E66F5'},
      ],
      'markers': [
        {
          'markerId': 12,
          'kind': 'player',
          'playerId': 'p1',
          'nickname': 'Alex',
          'teamId': 'blue',
        },
      ],
    });
    expect(mapping.markers.single.kind, MarkerKind.player);
    expect(mapping.markers.single.nickname, 'Alex');
    expect(mapping.teams.single.name, 'Blue Team');
  });

  test('missing configuration fails before sending a request', () async {
    final api = HttpSessionApi(
      address: const BackendAddress(''),
      client: MockClient((_) async => throw StateError('Must not send')),
    );
    addTearDown(api.close);
    await expectLater(
      api.create(),
      throwsA(
        isA<SessionFailure>().having(
          (error) => error.message,
          'message',
          contains('not configured'),
        ),
      ),
    );
  });
}
