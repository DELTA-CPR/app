import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'marker_stub.dart' if (dart.library.io) 'marker_codec.dart';
import 'validation.dart';
import 'marker_page.dart';

Future<void> printReusableCards(BuildContext context) async {
  try {
    final data = await rootBundle.load('assets/cards/aruco-4x4-50.pdf');
    await Printing.layoutPdf(
      name: 'ArUco 00-49',
      format: PdfPageFormat.a4,
      dynamicLayout: false,
      onLayout: (_) async => Uint8List.sublistView(data),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tisk se nezdařil. Zkuste to znovu.')),
      );
    }
  }
}

Future<void> printCard(
  BuildContext context,
  String label, {
  String? lobbyPayload,
  int? marker,
}) async {
  try {
    final image = marker == null ? null : await compute(markerPng, marker);
    await Printing.layoutPdf(
      name: label,
      dynamicLayout: marker == null,
      onLayout: (format) async {
        final doc = pw.Document();
        if (marker != null && image != null) {
          addMarkerPage(doc, marker, image);
          return doc.save();
        }
        doc.addPage(
          pw.Page(
            pageFormat: format,
            build: (_) => pw.Center(
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: lobbyPayload!,
                    width: 160,
                    height: 160,
                  ),
                  pw.SizedBox(height: 32),
                  pw.Text(label),
                ],
              ),
            ),
          ),
        );
        return doc.save();
      },
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Printing failed. Check your printer and try again.'),
        ),
      );
    }
  }
}

class ScanMarkerButton extends StatefulWidget {
  const ScanMarkerButton({
    super.key,
    required this.onRead,
    this.label = 'Scan ArUco marker',
    this.onScanStarted,
    this.beforeScan,
    this.onScanFinished,
  });
  final ValueChanged<int>? onRead;
  final String label;
  final VoidCallback? onScanStarted;
  final Future<void> Function()? beforeScan;
  final VoidCallback? onScanFinished;

  @override
  State<ScanMarkerButton> createState() => _ScanMarkerButtonState();
}

class _ScanMarkerButtonState extends State<ScanMarkerButton> {
  bool _busy = false;
  Future<void> _scan() async {
    final onFinished = widget.onScanFinished;
    widget.onScanStarted?.call();
    setState(() => _busy = true);
    try {
      await widget.beforeScan?.call();
      if (!mounted) return;
      final photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        requestFullMetadata: false,
      );
      if (photo == null) return;
      final id = await compute(readMarker, await photo.readAsBytes());
      if (!mounted) return;
      if (id == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Photograph one complete marker on a white background and try again.',
            ),
          ),
        );
      } else {
        widget.onRead?.call(id);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Camera unavailable. Allow camera access or enter the marker ID.',
            ),
          ),
        );
      }
    } finally {
      onFinished?.call();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        ![
          TargetPlatform.android,
          TargetPlatform.iOS,
        ].contains(defaultTargetPlatform)) {
      return const SizedBox.shrink();
    }
    return TextButton.icon(
      onPressed: _busy || widget.onRead == null ? null : _scan,
      icon: const Icon(Icons.camera_alt_outlined),
      label: Text(_busy ? 'Reading marker…' : widget.label),
    );
  }
}

class LobbyScanner extends StatefulWidget {
  const LobbyScanner({super.key});

  @override
  State<LobbyScanner> createState() => _LobbyScannerState();
}

class _LobbyScannerState extends State<LobbyScanner> {
  bool _finished = false;
  String? _error;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan lobby QR')),
    body: Column(
      children: [
        Expanded(
          child: MobileScanner(
            onDetect: (capture) {
              if (_finished) return;
              for (final barcode in capture.barcodes) {
                final code = lobbyCodeFromQr(barcode.rawValue);
                if (code != null) {
                  _finished = true;
                  Navigator.pop(context, code);
                  return;
                }
              }
              if (_error == null) {
                setState(
                  () => _error = 'Scan the QR code shared by the lobby host.',
                );
              }
            },
            errorBuilder: (context, error) => const Center(
              child: Text(
                'Camera unavailable. Check camera permission, then reopen the scanner or enter the code.',
              ),
            ),
          ),
        ),
        if (_error != null)
          Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
      ],
    ),
  );
}
