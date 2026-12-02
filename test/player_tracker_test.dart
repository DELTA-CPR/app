import 'dart:typed_data';
import 'dart:ui';

import 'package:app/detection/player_tracker.dart';
import 'package:app/detection/scene_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'remembers a visible marker briefly while its person remains tracked',
    () {
      final tracker = PlayerTracker();
      final now = DateTime.utc(2026);
      final person = (box: const Rect.fromLTRB(.1, .1, .6, .9), score: .9);
      SceneFrame frame(Map<int, Rect> markers) => SceneFrame(
        Uint8List(0),
        [person],
        markers.keys.toList(),
        markerBoxes: markers,
      );
      expect(
        tracker
            .update(frame({23: const Rect.fromLTRB(.2, .2, .3, .3)}), now)
            .single
            .markerId,
        23,
      );
      expect(
        tracker
            .update(frame({}), now.add(const Duration(seconds: 1)))
            .single
            .markerId,
        23,
      );
      expect(
        tracker.update(frame({}), now.add(const Duration(seconds: 3))),
        isEmpty,
      );
    },
  );
  test('rejects a marker overlapping multiple people', () {
    final tracker = PlayerTracker();
    final frame = SceneFrame(
      Uint8List(0),
      [
        (box: const Rect.fromLTRB(0, 0, .7, 1), score: .9),
        (box: const Rect.fromLTRB(.3, 0, 1, 1), score: .9),
      ],
      [1],
      markerBoxes: {1: const Rect.fromLTRB(.4, .2, .5, .3)},
    );
    expect(tracker.update(frame, DateTime.now()), isEmpty);
  });
}
