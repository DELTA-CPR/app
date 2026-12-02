import 'code_cards.dart';

import 'package:app/src/session_controller.dart';
import 'package:app/src/validation.dart';
import 'package:material_ui/material_ui.dart';

/// Manual marker entry for pending members and hosts who also play.
class PlayerSignInForm extends StatefulWidget {
  /// Uses the current session credential to identify a registered player.
  const PlayerSignInForm({super.key, required this.controller});

  /// Session state owning the device-link operation.
  final SessionController controller;

  @override
  State<PlayerSignInForm> createState() => _PlayerSignInFormState();
}

class _PlayerSignInFormState extends State<PlayerSignInForm> {
  final _form = GlobalKey<FormState>();
  final _marker = TextEditingController();

  void _submit() {
    if (!widget.controller.busy && _form.currentState?.validate() == true) {
      widget.controller.linkDevice(_marker.text);
    }
  }

  @override
  Widget build(BuildContext context) => Card.outlined(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Player sign-in',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            const Text(
              'Your host must register your nickname, team, and marker first. Enter that marker ID to sign in on this device.',
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _marker,
              enabled: !widget.controller.busy,
              decoration: const InputDecoration(labelText: 'Player marker ID'),
              keyboardType: TextInputType.number,
              validator: validateMarkerId,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            ScanMarkerButton(
              onRead: !widget.controller.busy
                  ? (id) => _marker.text = id.toString()
                  : null,
            ),
            FilledButton(
              onPressed: widget.controller.busy ? null : _submit,
              child: const Text('Sign in as player'),
            ),
            if (widget.controller.busy)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(semanticsLabel: 'Signing in'),
              ),
          ],
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _marker.dispose();
    super.dispose();
  }
}

/// Host-only registration using the backend's one-marker-per-player contract.
class PlayerRegistrationForm extends StatefulWidget {
  /// Displays nickname, team, and manual marker fields.
  const PlayerRegistrationForm({super.key, required this.controller});

  /// Live lobby state used to authorize and submit registrations.
  final SessionController controller;

  @override
  State<PlayerRegistrationForm> createState() => _PlayerRegistrationFormState();
}

class _PlayerRegistrationFormState extends State<PlayerRegistrationForm> {
  final _form = GlobalKey<FormState>();
  final _nickname = TextEditingController();
  final _marker = TextEditingController();
  String? _teamId;

  Future<void> _submit() async {
    if (!widget.controller.canRegister ||
        _form.currentState?.validate() != true) {
      return;
    }
    final team = _teamId;
    if (team == null) return;
    final registered = await widget.controller.registerPlayer(
      _nickname.text,
      team,
      _marker.text,
    );
    if (!mounted || !registered) return;
    _nickname.clear();
    _marker.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Player registered. They can now sign in with their marker ID.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final teams = controller.mapping?.teams ?? [];
    final selected = teams.any((team) => team.teamId == _teamId)
        ? _teamId
        : null;
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Register a player',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              const Text(
                'Assign one marker ID to each player. Use a different ID for every player and spawn point.',
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nickname,
                enabled: controller.canRegister,
                decoration: const InputDecoration(labelText: 'Nickname'),
                validator: validateNickname,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey(selected),
                initialValue: selected,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Team'),
                items: teams
                    .map(
                      (team) => DropdownMenuItem(
                        value: team.teamId,
                        child: Text(team.name),
                      ),
                    )
                    .toList(),
                onChanged: controller.canRegister
                    ? (value) => setState(() => _teamId = value)
                    : null,
                validator: (value) => value == null ? 'Choose a team.' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _marker,
                enabled: controller.canRegister,
                decoration: const InputDecoration(
                  labelText: 'Marker ID',
                  helperText: 'Use an ID from the server’s marker dictionary.',
                ),
                keyboardType: TextInputType.number,
                validator: validateMarkerId,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              ScanMarkerButton(
                onRead: controller.canRegister
                    ? (id) => _marker.text = id.toString()
                    : null,
              ),
              FilledButton.icon(
                onPressed: controller.canRegister ? _submit : null,
                icon: const Icon(Icons.person_add_outlined),
                label: const Text('Register player'),
              ),
              if (!controller.canRegister)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Registration is available when connected to a lobby that has not started.',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nickname.dispose();
    _marker.dispose();
    super.dispose();
  }
}

class HomeRegistrationForm extends StatefulWidget {
  /// Displays nickname, team, and manual marker fields.
  const HomeRegistrationForm({super.key, required this.controller});

  /// Live lobby state used to authorize and submit registrations.
  final SessionController controller;

  @override
  State<HomeRegistrationForm> createState() => _HomeRegistrationFormState();
}

class _HomeRegistrationFormState extends State<HomeRegistrationForm> {
  final _form = GlobalKey<FormState>();
  final _nickname = TextEditingController();
  final _marker = TextEditingController();
  String? _teamId;

  Future<void> _submit() async {
    if (!widget.controller.canRegister ||
        _form.currentState?.validate() != true) {
      return;
    }
    final team = _teamId;
    if (team == null) return;
    final registered = await widget.controller.registerHome(
      _nickname.text,
      team,
      _marker.text,
    );
    if (!mounted || !registered) return;
    _nickname.clear();
    _marker.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Home registered. Print its marker below.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final teams = controller.mapping?.teams ?? [];
    final selected = teams.any((team) => team.teamId == _teamId)
        ? _teamId
        : null;
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Register a home',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              const Text(
                'Assign a home to a team using a marker ID distinct from all player and home markers.',
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nickname,
                enabled: controller.canRegister,
                decoration: const InputDecoration(labelText: 'Home name'),
                validator: (value) =>
                    value == null ||
                        value.trim().isEmpty ||
                        value.trim().length > 64
                    ? 'Enter a home name of 1?64 characters.'
                    : null,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                key: ValueKey(selected),
                initialValue: selected,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Team'),
                items: teams
                    .map(
                      (team) => DropdownMenuItem(
                        value: team.teamId,
                        child: Text(team.name),
                      ),
                    )
                    .toList(),
                onChanged: controller.canRegister
                    ? (value) => setState(() => _teamId = value)
                    : null,
                validator: (value) => value == null ? 'Choose a team.' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _marker,
                enabled: controller.canRegister,
                decoration: const InputDecoration(
                  labelText: 'Marker ID',
                  helperText: 'Use an ID from the server’s marker dictionary.',
                ),
                keyboardType: TextInputType.number,
                validator: validateMarkerId,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              ScanMarkerButton(
                onRead: controller.canRegister
                    ? (id) => _marker.text = id.toString()
                    : null,
              ),
              FilledButton.icon(
                onPressed: controller.canRegister ? _submit : null,
                icon: const Icon(Icons.home_outlined),
                label: const Text('Register home'),
              ),
              if (!controller.canRegister)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Registration is available when connected to a lobby that has not started.',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nickname.dispose();
    _marker.dispose();
    super.dispose();
  }
}
