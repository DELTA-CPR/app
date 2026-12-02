import 'dart:io';

import 'package:app/src/marker_codec.dart';
import 'package:app/src/validation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

void main() {
  test('lobby QR accepts the join link issued by the API', () {
    expect(lobbyCodeFromQr('gameoftag://join?code=ABC123'), 'ABC123');
    expect(lobbyCodeFromQr('https://example.com/?code=ABC123'), isNull);
    expect(lobbyCodeFromQr('gameoftag://join?code=A'), isNull);
  });
  test('printed markers round-trip with the white margin of the card', () {
    for (final id in [0, 23, 49]) {
      final image = cv.imdecode(markerPng(id), cv.IMREAD_GRAYSCALE);
      final white = cv.Scalar.all(255);
      final page = cv.copyMakeBorder(
        image,
        64,
        64,
        64,
        64,
        cv.BORDER_CONSTANT,
        value: white,
      );
      try {
        expect(readMarker(cv.imencode('.png', page).$2), id);
      } finally {
        page.dispose();
        white.dispose();
        image.dispose();
      }
    }
    expect(
      readMarker(File('test/fixtures/basketball.jpg').readAsBytesSync()),
      isNull,
    );
  });
}
