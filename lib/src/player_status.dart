import 'package:material_ui/material_ui.dart';

import 'session_controller.dart';
import 'code_cards.dart';

/// Shows the caller's server-driven state and automatic respawn countdown.
class PlayerStatusCard extends StatelessWidget {
  const PlayerStatusCard({
    super.key,
    required this.controller,
    this.beforeScan,
    this.onScanFinished,
  });
  final Future<void> Function()? beforeScan;
  final VoidCallback? onScanFinished;

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.selfState;
    if (state == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final title = switch (state.status) {
      'respawning' =>
        controller.requiresHome
            ? 'Return to your home base'
            : 'Respawning automatically',
      'protected' => 'Protected',
      _ => 'You are alive',
    };
    final icon = switch (state.status) {
      'respawning' => Icons.hourglass_bottom,
      'protected' => Icons.shield_outlined,
      _ => Icons.check_circle_outline,
    };
    final configuredDelay = controller.snapshot?.config['respawnSeconds'];
    final respawnDelay = configuredDelay is int
        ? configuredDelay
        : SessionController.respawnSeconds;
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (state.isRespawning) ...[
                    if (!controller.requiresHome)
                      _RespawnCountdown(controller: controller),
                    if (controller.baseScanEnabled)
                      HomeScanAction(
                        controller: controller,
                        beforeScan: beforeScan,
                        onScanFinished: onScanFinished,
                      ),
                  ] else
                    Text(
                      state.status == 'protected'
                          ? 'You cannot be hit until protection ends.'
                          : controller.requiresHome
                          ? 'If you are hit, scan your home base to return.'
                          : 'Fire at enemy players. If you are hit, you will respawn automatically after $respawnDelay seconds.',
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RespawnCountdown extends StatelessWidget {
  const _RespawnCountdown({required this.controller});

  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final remaining = controller.respawnRemaining;
    if (remaining == null) {
      return const Text('Waiting for the respawn timer…');
    }
    if (remaining <= Duration.zero) {
      return const Text('Returning to the game…');
    }
    return TweenAnimationBuilder<Duration>(
      tween: Tween(begin: remaining, end: Duration.zero),
      duration: remaining,
      builder: (context, value, _) {
        final seconds = (value.inMilliseconds / 1000).ceil();
        return Text(
          seconds > 0
              ? 'Back in $seconds ${seconds == 1 ? 'second' : 'seconds'}.'
              : 'Returning to the game…',
        );
      },
    );
  }
}

class HomeScanAction extends StatefulWidget {
  const HomeScanAction({
    super.key,
    required this.controller,
    this.beforeScan,
    this.onScanFinished,
  });
  final Future<void> Function()? beforeScan;
  final VoidCallback? onScanFinished;
  final SessionController controller;
  @override
  State<HomeScanAction> createState() => _HomeScanActionState();
}

class _HomeScanActionState extends State<HomeScanAction> {
  Object? _scan;
  String? _powerUpId;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (widget.controller.snapshot!.homePowerUps.isNotEmpty)
        Wrap(
          spacing: 8,
          children: [
            for (final effect in widget.controller.snapshot!.homePowerUps)
              ChoiceChip(
                label: Text(effect.label),
                selected: _powerUpId == effect.id,
                onSelected: widget.controller.canScanHome
                    ? (selected) => setState(
                        () => _powerUpId = selected ? effect.id : null,
                      )
                    : null,
              ),
          ],
        ),
      ScanMarkerButton(
        label: 'Scan home to respawn',
        beforeScan: widget.beforeScan,
        onScanFinished: widget.onScanFinished,
        onScanStarted: () => _scan = widget.controller.beginHomeScan(),
        onRead: widget.controller.canScanHome
            ? (id) async {
                final scan = _scan;
                if (scan != null) {
                  await widget.controller.confirmHome(
                    id,
                    scan,
                    powerUpId: _powerUpId,
                  );
                }
              }
            : null,
      ),
      if (widget.controller.busy) const LinearProgressIndicator(),
      if (widget.controller.actionError case final error?) Text(error),
      if (widget.controller.error case final error?) ...[
        Text(error),
        TextButton(
          onPressed: widget.controller.busy ? null : widget.controller.connect,
          child: const Text('Retry connection'),
        ),
      ],
    ],
  );
}
