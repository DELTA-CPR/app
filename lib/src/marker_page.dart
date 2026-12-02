import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Identical A4 layout for the printable deck and a single player's card.
void addMarkerPage(pw.Document document, int id, Uint8List png) {
  const size = 198 * PdfPageFormat.mm;
  final image = pw.MemoryImage(png);
  document.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Stack(
        children: [
          pw.Center(
            child: pw.Image(image, width: size, height: size),
          ),
          pw.Positioned(
            bottom: 17 * PdfPageFormat.mm,
            left: 0,
            right: 0,
            child: pw.Center(
              child: pw.Text(
                'ArUco ${id.toString().padLeft(2, '0')}',
                style: pw.TextStyle(fontSize: 20),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
