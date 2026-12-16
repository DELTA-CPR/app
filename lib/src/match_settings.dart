import 'package:material_ui/material_ui.dart';

import 'match_rules.dart';
import 'session_controller.dart';

class MatchSettingsButton extends StatelessWidget {
  const MatchSettingsButton({super.key, required this.controller});
  final SessionController controller;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.tune),
    label: const Text('Match settings'),
    onPressed: controller.canRegister
        ? () => showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => _SettingsDialog(controller: controller),
          )
        : null,
  );
}

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({required this.controller});
  final SessionController controller;
  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  final form = GlobalKey<FormState>();
  final changes = <String, dynamic>{};
  late final Map<String, dynamic> config;
  late bool friendly;
  late String visibility;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    config = widget.controller.snapshot!.config;
    friendly = config['friendlyFire'] == true;
    final value = config['eliminationVisibility'];
    visibility = value is String && visibilityLabels.containsKey(value)
        ? value
        : 'all';
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    setState(() {
      saving = true;
      error = null;
    });
    final controller = widget.controller;
    final ok = await controller.saveMatchSettings({
      ...changes,
      'friendlyFire': friendly,
      'eliminationVisibility': visibility,
    });
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      saving = false;
      error =
          controller.actionError ??
          'Check your lobby connection and try again.';
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Match settings'),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final field in RuleField.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextFormField(
                  key: ValueKey(field),
                  enabled: !saving,
                  initialValue: field.read(config)?.toString() ?? '',
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: field == RuleField.size,
                  ),
                  decoration: InputDecoration(
                    labelText: field.label,
                    helperText: field == RuleField.duration
                        ? 'Leave empty for no time limit'
                        : field == RuleField.respawn &&
                              widget.controller.requiresHome
                        ? 'Inactive while a home scan is required'
                        : field == RuleField.size
                        ? '0.12 means 12% of the shorter side'
                        : null,
                    helperMaxLines: 3,
                    errorMaxLines: 3,
                  ),
                  validator: field.validate,
                  onSaved: (value) =>
                      changes[field.key] = field.parse(value ?? ''),
                ),
              ),
            DropdownButtonFormField<String>(
              initialValue: visibility,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Who sees eliminations?',
              ),
              items: [
                for (final option in visibilityLabels.entries)
                  DropdownMenuItem(
                    value: option.key,
                    child: Text(option.value),
                  ),
              ],
              onChanged: saving
                  ? null
                  : (value) => visibility = value ?? visibility,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Friendly fire'),
              value: friendly,
              onChanged: saving
                  ? null
                  : (value) => setState(() => friendly = value),
            ),
            if (saving) const LinearProgressIndicator(),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(error == null ? 'Save' : 'Retry'),
        ),
      ],
    ),
  );
}
