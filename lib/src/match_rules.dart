enum RuleField {
  duration('matchDurationSeconds', 'Match duration (s)', 10, 86400, null),
  respawn('respawnSeconds', 'Automatic respawn (s)', 0, 3600, 10),
  protection('spawnProtectionSeconds', 'Spawn protection (s)', 0, 300, 0),
  size('crosshairSize', 'Crosshair size (fraction of short side)', 0, 1, 0.12),
  window('fireWindowMs', 'Fire window (ms)', 10, 5000, 150),
  targets('maxTargetsPerShot', 'Max targets per shot', 1, 16, 8);

  const RuleField(this.key, this.label, this.min, this.max, this.fallback);
  final String key, label;
  final int min, max;
  final num? fallback;

  num? parse(String input) {
    final raw = input.trim();
    final value = this == size
        ? double.tryParse(raw.replaceAll(',', '.'))
        : int.tryParse(raw);
    if (value == null ||
        !value.isFinite ||
        value < min ||
        value > max ||
        (this == size && value == 0)) {
      return null;
    }
    return value;
  }

  num? read(Map<String, dynamic> config) => parse('${config[key]}') ?? fallback;

  String? validate(String? input) {
    final raw = input?.trim() ?? '';
    if (this == duration && raw.isEmpty) return null;
    if (parse(raw) != null) return null;
    return this == size
        ? 'Enter a number above 0 and up to 1'
        : 'Enter a whole number from $min to $max';
  }
}

const visibilityLabels = {
  'all': 'Everyone',
  'team': 'Team only',
  'victim': 'Eliminated player only',
};
