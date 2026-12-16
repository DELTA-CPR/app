import 'target_screen.dart';

import 'package:flutter/foundation.dart' show kReleaseMode;

import 'package:app/src/game_connection.dart';
import 'package:app/src/screens.dart';
import 'package:app/src/session_api.dart';
import 'package:app/src/session_controller.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

/// The Game of Tag entry point; dependencies may be supplied by tests.
class TagApp extends StatefulWidget {
  /// Creates the app, optionally using a caller-owned controller.
  const TagApp({super.key, this.controller});

  /// Injected controller; the caller retains disposal responsibility.
  final SessionController? controller;

  @override
  State<TagApp> createState() => _TagAppState();
}

class _TagAppState extends State<TagApp> {
  late final SessionController _controller;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    const address = BackendAddress(
      String.fromEnvironment(
        'BACKEND_BASE_URL',
        defaultValue: kReleaseMode ? BackendAddress.productionOrigin : '',
      ),
    );
    _controller =
        widget.controller ??
        SessionController(
          api: HttpSessionApi(address: address, client: http.Client()),
          connectionFactory: (token) => SignalRGameConnection(
            address: address,
            token: token,
            playerId: () => _controller.access?.player?.playerId,
          ),
        );
    _router = GoRouter(
      refreshListenable: _controller,
      redirect: _redirect,
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => WelcomeScreen(controller: _controller),
        ),
        GoRoute(
          path: '/join',
          builder: (_, _) => JoinScreen(controller: _controller),
        ),
        GoRoute(
          path: '/lobby',
          builder: (_, _) => LobbyScreen(controller: _controller),
          routes: [
            GoRoute(
              path: 'target',
              builder: (_, _) => TargetScreen(controller: _controller),
            ),
          ],
        ),
      ],
    );
  }

  String? _redirect(BuildContext context, GoRouterState state) {
    if (state.uri.path == '/lobby/target') {
      if (_controller.access == null) return '/';
      if (_controller.access?.player == null ||
          _controller.snapshot?.status != 'running') {
        return '/lobby';
      }
      return null;
    }
    if (_controller.access != null && state.uri.path != '/lobby') {
      return '/lobby';
    }
    if (_controller.access == null && state.uri.path == '/lobby') return '/';
    return null;
  }

  ThemeData _theme(Brightness brightness) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF126B54),
      brightness: brightness,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Game of Tag',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    routerConfig: _router,
  );

  @override
  void dispose() {
    _router.dispose();
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }
}
