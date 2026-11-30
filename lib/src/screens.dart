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
      return _Page(
        title: access.isAdmin ? 'Your lobby' : 'Lobby joined',
        children: [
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
          _CodeCard(code: access.sessionCode, canCopy: access.isAdmin),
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
          if (access.isAdmin) PlayerRegistrationForm(controller: controller),
          if (access.player == null && !access.isAdmin)
            PlayerSignInForm(controller: controller),
          if (access.player == null && access.isAdmin)
            ExpansionTile(
              title: const Text('Sign in as a player (optional)'),
              children: [PlayerSignInForm(controller: controller)],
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
            : 'Session status: ${controller.snapshot!.status}. '
                  'Gameplay is not available in this version.',
      ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code, required this.canCopy});
  final String code;
  final bool canCopy;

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
