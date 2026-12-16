import 'match_settings.dart';
import 'player_status.dart';
import 'home_roster.dart';
import 'session_api.dart';

import 'package:url_launcher/url_launcher.dart';

import 'power_up_controls.dart';
import 'code_cards.dart';
import 'models.dart';

import 'package:qr_flutter/qr_flutter.dart';
import 'package:app/src/session_controller.dart';
import 'package:app/src/lobby_roster.dart';
import 'package:app/src/player_forms.dart';
import 'package:app/src/validation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Session entry, with no account or marker requirements invented by the app.
class WelcomeScreen extends StatelessWidget {
  /// Displays creation and joining actions for the current controller.
  const WelcomeScreen({super.key, required this.controller});

  /// State shared across the entry and lobby screens.
  final SessionController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _Page(
      title: 'Game of Tag',
      children: [
        const _Hero(
          icon: Icons.radar_rounded,
          eyebrow: 'GET YOUR TEAM TOGETHER',
          title: 'Every game starts here.',
          description: 'Create a lobby for your group, or enter the code shared by your host.',
        ),
        _ErrorNotice(message: controller.error),
        FilledButton.icon(
          onPressed: controller.busy ? null : controller.create,
          icon: const Icon(Icons.add),
          label: const Text('Create lobby'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: controller.busy ? null : () => context.go('/join'),
          icon: const Icon(Icons.login),
          label: const Text('Join by code'),
        ),
        TextButton.icon(
          icon: const Icon(Icons.print_outlined),
          label: const Text('Vytisknout sadu ArUco karet'),
          onPressed: () => printReusableCards(context),
        ),
        TextButton(
          onPressed: () async {
            final uri = Uri.parse(
              '${BackendAddress.productionOrigin}/privacy.html',
            );
            try {
              if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                return;
              }
            } catch (_) {
              // The browser may be unavailable on a managed device.
            }
            if (!context.mounted) return;
            await showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Odkaz se nepodařilo otevřít'),
                content: SelectableText(uri.toString()),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Zavřít'),
                  ),
                ],
              ),
            );
          },
          child: const Text('Ochrana soukromí a podmínky hry'),
        ),
        if (controller.busy) const _Progress(label: 'Creating your lobby…'),
        const SizedBox(height: 28),
        const Text(
          'No account needed. Your access lasts until you leave or close the app.',
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

/// Manual session code entry; the API determines which codes are valid.
class JoinScreen extends StatefulWidget {
  /// Creates the manual code-entry screen.
  const JoinScreen({super.key, required this.controller});

  /// Session state and bootstrap commands.
  final SessionController controller;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();

  void _submit() {
    if (!widget.controller.busy && _formKey.currentState!.validate()) {
      widget.controller.join(_code.text);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => _Page(
      title: 'Join a lobby',
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back),
        onPressed: widget.controller.busy ? null : () => context.go('/'),
      ),
      children: [
        const _Hero(
          icon: Icons.meeting_room_outlined,
          eyebrow: 'JOIN YOUR GROUP',
          title: 'Got a lobby code?',
          description: 'Ask your host for the code and enter it below.',
        ),
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _code,
            enabled: !widget.controller.busy,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Lobby code',
              hintText: 'Enter the code',
            ),
            validator: validateSessionCode,
            onFieldSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 20),
        _ErrorNotice(message: widget.controller.error),
        FilledButton(
          onPressed: widget.controller.busy ? null : _submit,
          child: const Text('Join lobby'),
        ),
        if (Theme.of(context).platform == TargetPlatform.android)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text(
              'Při skenování QR kódu použije aplikace kameru. Čtečka Google ML Kit '
              'zpracuje obraz v telefonu a Googlu odesílá identifikátor instalace '
              'a diagnostiku zařízení a použití čtečky. Kód můžeš zadat i ručně.',
            ),
          ),
        TextButton.icon(
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Scan lobby QR'),
          onPressed: widget.controller.busy
              ? null
              : () async {
                  final code = await Navigator.of(context).push<String>(
                    MaterialPageRoute(builder: (_) => const LobbyScanner()),
                  );
                  if (!mounted || code == null) return;
                  _code.text = code;
                  _submit();
                },
        ),
        if (widget.controller.busy)
          const _Progress(label: 'Joining the lobby…'),
      ],
    ),
  );

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }
}

/// Shows an administrator lobby or the pending-member confirmation.
class LobbyScreen extends StatelessWidget {
  /// Displays the access granted by session bootstrap.
  const LobbyScreen({super.key, required this.controller});

  /// Current credentials, connection status, and snapshot.
  final SessionController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final access = controller.access;
      if (access == null) return const SizedBox.shrink();
      final snapshot = controller.snapshot;
      if (snapshot?.status == 'ended') {
        return _Page(
          title: 'Konec zápasu',
          children: [
            _Standings(
              snapshot: snapshot!,
              teams: controller.mapping?.teams ?? [],
              finalScore: true,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: controller.leave,
              child: const Text('Zpět na úvod'),
            ),
          ],
        );
      }
      return _Page(
        title: access.isAdmin ? 'Your lobby' : 'Lobby joined',
        children: [
          if (snapshot?.status == 'running') ...[
            _Standings(
              snapshot: snapshot!,
              teams: controller.mapping?.teams ?? [],
            ),
            if (controller.selfState != null) ...[
              const SizedBox(height: 12),
              PlayerStatusCard(controller: controller),
            ],
            if (access.isAdmin)
              OutlinedButton(
                onPressed: controller.canEndMatch
                    ? () async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Ukončit zápas?'),
                            content: const Text(
                              'Tím uzavřeš skóre pro všechny týmy.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Pokračovat ve hře'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Ukončit'),
                              ),
                            ],
                          ),
                        );
                        if (confirmed == true && context.mounted) {
                          await controller.endMatch();
                        }
                      }
                    : null,
                child: const Text('Ukončit zápas'),
              ),
            const SizedBox(height: 16),
          ],
          _Hero(
            icon: access.isAdmin
                ? Icons.groups_outlined
                : Icons.check_circle_outline,
            eyebrow: access.isAdmin ? 'YOU ARE THE HOST' : 'CODE ACCEPTED',
            title: access.isAdmin
                ? 'Bring your group together.'
                : 'You’ve joined the lobby.',
            description: access.isAdmin
                ? 'Share this code with your group so they can join.'
                : access.player == null
                ? 'Sign in with the player marker ID registered by your host.'
                : 'You are signed in. Your team roster updates automatically.',
          ),
          _CodeCard(
            payload: access.joinQrPayload,
            code: access.sessionCode,
            canCopy: access.isAdmin,
          ),
          const SizedBox(height: 20),
          if (access.canConnect)
            _AdminStatus(controller: controller)
          else
            const _InfoCard(
              icon: Icons.hourglass_empty,
              title: 'Player identification pending',
              description: 'Enter your registered marker ID below to connect to the live lobby.',
            ),
          const SizedBox(height: 16),
          if (access.player case final player?)
            _InfoCard(
              icon: Icons.person_outline,
              title: 'Signed in as ${player.nickname}',
              description:
                  'Team: ${controller.mapping?.teams.where((team) => team.teamId == player.teamId).firstOrNull?.name ?? player.teamId}',
            ),
          _ErrorNotice(message: controller.error),
          _ErrorNotice(message: controller.actionError),
          if (access.canConnect && controller.error != null)
            FilledButton.icon(
              onPressed: controller.busy ? null : controller.connect,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry connection'),
            ),
          if (access.isAdmin && controller.snapshot?.status == 'lobby')
            FilledButton(
              onPressed: controller.canRegister ? controller.startMatch : null,
              child: const Text('Start match'),
            ),
          if (access.isAdmin && controller.snapshot?.status == 'lobby')
            MatchSettingsButton(controller: controller),
          if (access.isAdmin && controller.snapshot?.status == 'lobby')
            PlayerRegistrationForm(controller: controller),
          if (access.isAdmin && controller.snapshot?.status == 'lobby') ...[
            SwitchListTile(
              title: const Text('Allow base-scan respawn'),
              value: controller.baseScanEnabled,
              onChanged: controller.canRegister
                  ? controller.setBaseScanEnabled
                  : null,
            ),
            if (controller.baseScanEnabled)
              SwitchListTile(
                title: const Text('Require home scan to respawn'),
                value: controller.requiresHome,
                onChanged: controller.canRegister
                    ? controller.setRequiresHome
                    : null,
              ),
            if (controller.baseScanEnabled &&
                controller.teamsWithoutBases.isNotEmpty)
              Text(
                'No base registered for: ${controller.teamsWithoutBases.join(', ')}. ${controller.requiresHome ? 'Register a base before starting.' : 'These teams can still respawn automatically after ${controller.automaticDelay} seconds.'}',
              ),
            HomeRegistrationForm(controller: controller),
            HomeRoster(controller: controller),
            PowerUpSetup(controller: controller),
          ],
          if (access.player == null && !access.isAdmin)
            PlayerSignInForm(controller: controller),
          if (access.player == null && access.isAdmin)
            ExpansionTile(
              title: const Text('Sign in as a player (optional)'),
              children: [PlayerSignInForm(controller: controller)],
            ),
          if (access.player != null && controller.snapshot?.status == 'running')
            FilledButton.icon(
              onPressed: () => context.go('/lobby/target'),
              icon: const Icon(Icons.camera_alt),
              label: const Text('Otevřít hru'),
            ),
          if (access.canConnect) LobbyRoster(controller: controller),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: controller.leave,
            child: const Text('Leave lobby'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Leaving clears your access on this device.',
            textAlign: TextAlign.center,
          ),
        ],
      );
    },
  );
}

class _AdminStatus extends StatelessWidget {
  const _AdminStatus({required this.controller});
  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final label = switch (controller.connectionStatus) {
      LobbyConnectionStatus.disconnected => 'Not connected',
      LobbyConnectionStatus.connecting => 'Connecting to lobby…',
      LobbyConnectionStatus.syncing => 'Refreshing lobby…',
      LobbyConnectionStatus.connected => 'Connected to lobby',
      LobbyConnectionStatus.reconnecting => 'Reconnecting…',
    };
    return Semantics(
      liveRegion: true,
      child: _InfoCard(
        icon: Icons.wifi,
        title: label,
        description: controller.snapshot == null
            ? 'Waiting for the latest lobby state.'
            : 'Session status: ${controller.snapshot!.status}.',
      ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({
    required this.payload,
    required this.code,
    required this.canCopy,
  });
  final String code;
  final bool canCopy;
  final String? payload;

  Future<void> _copy(BuildContext context) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Lobby code copied')));
      }
    } on PlatformException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not copy. Select the code to copy it.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Card.filled(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Text('LOBBY CODE'),
          const SizedBox(height: 12),
          SelectableText(
            code,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          if (payload case final data?) ...[
            QrImageView(data: data, size: 172, backgroundColor: Colors.white),
            TextButton.icon(
              onPressed: () =>
                  printCard(context, 'Lobby $code', lobbyPayload: data),
              icon: const Icon(Icons.print),
              label: const Text('Print lobby QR'),
            ),
          ],
          if (canCopy) ...[
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => _copy(context),
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copy code'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children, this.leading});
  final String title;
  final List<Widget> children;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      leading: leading,
      automaticallyImplyLeading: false,
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String eyebrow;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 48, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 24),
        Text(eyebrow, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 12),
        Text(
          title,
          style: Theme.of(context).textTheme.headlineLarge
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Text(description, style: Theme.of(context).textTheme.bodyLarge),
      ],
    ),
  );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.description,
  });
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Card.outlined(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(description),
        ],
      ),
    ),
  );
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({this.message});
  final String? message;

  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              message!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        );
}

class _Progress extends StatelessWidget {
  const _Progress({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: Column(
      children: [
        LinearProgressIndicator(semanticsLabel: label),
        const SizedBox(height: 12),
        Text(label),
      ],
    ),
  );
}

class _Standings extends StatelessWidget {
  const _Standings({
    required this.snapshot,
    required this.teams,
    this.finalScore = false,
  });
  final GameSnapshot snapshot;
  final List<LobbyTeam> teams;
  final bool finalScore;

  @override
  Widget build(BuildContext context) {
    final rows = snapshot.standings;
    String name(String id) =>
        teams.where((team) => team.teamId == id).firstOrNull?.name ?? id;
    final tied = rows.length > 1 && rows.first.points == rows[1].points;
    int rank = 0;
    final tiles = <Widget>[];
    for (final (index, row) in rows.indexed) {
      if (index == 0 || rows[index - 1].points != row.points) rank = index + 1;
      tiles.add(
        ListTile(
          leading: Text('$rank.'),
          title: Text(name(row.teamId)),
          trailing: Text('${row.points}'),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (finalScore && rows.isNotEmpty)
              Text(
                tied ? 'Remíza' : 'Vítězí ${name(rows.first.teamId)}',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            Text(
              'Pořadí týmů podle eliminací',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (rows.isEmpty) const Text('Skóre není dostupné.'),
            ...tiles,
          ],
        ),
      ),
    );
  }
}
