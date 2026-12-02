import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

cv.ArucoDictionary _dictionary() =>
    cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_4X4_50);

Uint8List markerPng(int id) {
  if (id < 0 || id >= 50) throw RangeError.range(id, 0, 49);
  final dictionary = _dictionary();
  try {
    final marker = dictionary.generateImageMarker(id, 480);
    try {
      final (ok, png) = cv.imencode('.png', marker);
      if (!ok) throw StateError('Marker encoding failed');
      return png;
    } finally {
      marker.dispose();
    }
  } finally {
    dictionary.dispose();
  }
}

int? readMarker(Uint8List bytes) {
  final frame = cv.imdecode(bytes, cv.IMREAD_GRAYSCALE);
  try {
    if (frame.isEmpty) return null;
    final dictionary = _dictionary();
    final parameters = cv.ArucoDetectorParameters.empty();
    final detector = cv.ArucoDetector.create(dictionary, parameters);
    try {
      final (corners, ids, rejected) = detector.detectMarkers(frame);
      try {
        return ids.length == 1 ? ids.first : null;
      } finally {
        corners.dispose();
        ids.dispose();
        rejected.dispose();
      }
    } finally {
      detector.dispose();
      parameters.dispose();
      dictionary.dispose();
    }
  } finally {
    frame.dispose();
  }
}
