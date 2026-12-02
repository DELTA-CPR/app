import 'code_cards.dart';

import 'package:flutter/foundation.dart';
import 'package:app/src/models.dart';
import 'package:app/src/session_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Live team roster with device-release actions for the host.
class LobbyRoster extends StatelessWidget {
  /// Displays players grouped by the teams returned by the backend.
  const LobbyRoster({super.key, required this.controller});

  /// Session owner supplying the mapping and authorized host commands.
  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final table = controller.mapping;
    if (table == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Text(
          'Teams and players',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (table.teams.isEmpty) const Text('No teams have been loaded.'),
        ...table.teams.map(
          (team) => _TeamCard(
            team: team,
            controller: controller,
            players: table.markers
                .where(
                  (entry) =>
                      entry.kind == MarkerKind.player &&
                      entry.teamId == team.teamId,
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class _TeamCard extends StatelessWidget {
  const _TeamCard({
    required this.team,
    required this.players,
    required this.controller,
  });
  final SessionController controller;
  final LobbyTeam team;
  final List<MarkerMapping> players;

  @override
  Widget build(BuildContext context) => Card.outlined(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(team.name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          if (players.isEmpty)
            const Text('No players registered yet.')
          else
            SizedBox(
              height: players.length > 3 ? 300 : players.length * 100,
              child: ListView.builder(
                itemCount: players.length,
                itemBuilder: (context, index) =>
                    _PlayerRow(player: players[index], controller: controller),
              ),
            ),
        ],
      ),
    ),
  );
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({required this.player, required this.controller});
  final MarkerMapping player;
  final SessionController controller;

  Future<void> _release(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Release device link?'),
        content: Text(
          '${player.nickname ?? 'This player'} will be signed out of their current device and can sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Release device'),
          ),
        ],
      ),
    );
    final id = player.playerId;
    if (confirmed != true || id == null || !context.mounted) return;
    final released = await controller.releaseDevice(id);
    if (released && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Device link released. The player can sign in again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = controller.playerState(player.playerId);
    final details = <String>[
      if (controller.access?.isAdmin == true) 'Marker ID: ${player.markerId}',
      if (state?.status == 'respawning') 'Respawning',
      if (state?.status == 'protected') 'Protected',
    ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(player.nickname ?? 'Player'),
      subtitle: details.isEmpty ? null : Text(details.join(' · ')),
      trailing: Wrap(
        children: [
          if (controller.access?.isAdmin == true && !kIsWeb)
            IconButton(
              tooltip: 'Print marker ${player.markerId}',
              icon: const Icon(Icons.print_outlined),
              onPressed: () => printCard(
                context,
                'ArUco ${player.markerId.toString().padLeft(2, '0')}',
                marker: player.markerId,
              ),
            ),
          if (controller.access?.isAdmin == true &&
              player.playerId != controller.access?.player?.playerId &&
              controller.snapshot?.status == 'lobby')
            IconButton(
              tooltip: 'Release device for ${player.nickname ?? 'player'}',
              onPressed: controller.canRegister
                  ? () => _release(context)
                  : null,
              icon: const Icon(Icons.phonelink_erase),
            ),
        ],
      ),
    );
  }
}
