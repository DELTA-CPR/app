import 'dart:ui';

import '../detection/player_tracker.dart';
import 'match_rules.dart';

class AimRules {
  AimRules(Map<String, dynamic> config)
    : fraction = RuleField.size.read(config)!.toDouble(),
      window = Duration(milliseconds: RuleField.window.read(config)!.toInt());
  final double fraction;
  final Duration window;

  List<int> candidates(List<TrackedPlayer> players, Size image) {
    if (image.isEmpty) return [];
    final center = image.center(Offset.zero);
    final radius = image.shortestSide * fraction / 2;
    final distances = <int, double>{};
    for (final player in players) {
      final box = player.box;
      final rect = Rect.fromLTRB(
        box.left * image.width,
        box.top * image.height,
        box.right * image.width,
        box.bottom * image.height,
      );
      final closest = Offset(
        center.dx.clamp(rect.left, rect.right).toDouble(),
        center.dy.clamp(rect.top, rect.bottom).toDouble(),
      );
      if ((closest - center).distance <= radius) {
        distances[player.markerId] = (rect.center - center).distanceSquared;
      }
    }
    return distances.keys.toList()
      ..sort((a, b) => distances[a]!.compareTo(distances[b]!));
  }
}
