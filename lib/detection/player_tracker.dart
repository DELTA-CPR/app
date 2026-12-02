import 'dart:ui';

import 'scene_detector.dart';

class TrackedPlayer {
  TrackedPlayer(this.markerId, this.box, this.lastSeen);
  final int markerId;
  final Rect box;
  final DateTime lastSeen;
}

class PlayerTracker {
  List<TrackedPlayer> _previous = [];

  List<TrackedPlayer> update(SceneFrame frame, DateTime now) {
    final results = <TrackedPlayer>[];
    final used = <int>{};
    for (final person in frame.people) {
      final matches = frame.markerBoxes.entries
          .where((marker) => person.box.overlaps(marker.value))
          .toList();
      if (matches.length == 1) {
        final marker = matches.single;
        final overlappingPeople = frame.people
            .where((p) => p.box.overlaps(marker.value))
            .length;
        if (overlappingPeople == 1 && used.add(marker.key)) {
          results.add(TrackedPlayer(marker.key, person.box, now));
          continue;
        }
      }
      if (matches.isNotEmpty) continue;
      final candidates = _previous
          .where(
            (old) =>
                now.difference(old.lastSeen) <= const Duration(seconds: 2) &&
                old.box.overlaps(person.box) &&
                !used.contains(old.markerId) &&
                frame.people.where((p) => p.box.overlaps(old.box)).length == 1,
          )
          .toList();
      if (candidates.length == 1 && used.add(candidates.single.markerId)) {
        final old = candidates.single;
        results.add(TrackedPlayer(old.markerId, person.box, old.lastSeen));
      }
    }
    _previous = results;
    return results;
  }
}
