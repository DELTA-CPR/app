import 'package:material_ui/material_ui.dart';

import 'code_cards.dart';
import 'session_controller.dart';

class PowerUpSetup extends StatefulWidget {
  const PowerUpSetup({super.key, required this.controller});
  final SessionController controller;

  @override
  State<PowerUpSetup> createState() => _PowerUpSetupState();
}

class _PowerUpSetupState extends State<PowerUpSetup> {
  String _effect = 'random';
  int? _marker;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final state = controller.snapshot;
    if (state == null || state.powerUpCatalog.isEmpty) {
      return const SizedBox.shrink();
    }
    final labels = {for (final e in state.powerUpCatalog) e.id: e.label};
    final enabled = state.enabledPowerUps.toSet();
    final choices = {
      'random': 'Náhodný powerup',
      for (final e in labels.entries)
        if (enabled.contains(e.key)) e.key: e.value,
    };
    final selected = choices.containsKey(_effect) ? _effect : 'random';
    return Card.outlined(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Powerupy ve hře',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final effect in state.powerUpCatalog)
              CheckboxListTile(
                title: Text(effect.label),
                value: enabled.contains(effect.id),
                onChanged: controller.canRegister
                    ? (v) => controller.setPowerUpEnabled(effect.id, v == true)
                    : null,
              ),
            if (enabled.isEmpty)
              const Text('Pro aktivaci markerů povol alespoň jeden efekt.'),
            DropdownButtonFormField<String>(
              key: ValueKey(selected),
              initialValue: selected,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Efekt markeru'),
              items: choices.entries
                  .map(
                    (e) => DropdownMenuItem(value: e.key, child: Text(e.value)),
                  )
                  .toList(),
              onChanged: controller.canRegister
                  ? (v) => setState(() => _effect = v ?? 'random')
                  : null,
            ),
            ScanMarkerButton(
              label: 'Naskenovat marker powerupu',
              onRead: controller.canRegister && enabled.isNotEmpty
                  ? (id) => setState(() => _marker = id)
                  : null,
            ),
            if (_marker case final id?)
              FilledButton(
                onPressed: controller.canRegister && enabled.isNotEmpty
                    ? () async {
                        final saved = await controller.registerPowerUp(
                          id,
                          selected,
                        );
                        if (mounted && saved) setState(() => _marker = null);
                      }
                    : null,
                child: Text('Registrovat marker $id'),
              ),
            for (final m in state.powerUpMarkers)
              ListTile(
                title: Text(
                  m.effectId == 'random'
                      ? 'Náhodný powerup'
                      : labels[m.effectId] ?? m.effectId,
                ),
                subtitle: Text('Marker ${m.markerId}'),
                trailing: IconButton(
                  tooltip: 'Odebrat marker ${m.markerId}',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: controller.canRegister
                      ? () => controller.removePowerUp(m.markerId)
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
