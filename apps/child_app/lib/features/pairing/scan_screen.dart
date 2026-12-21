import 'package:fs_core/fs_core.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Scans the parent's pairing QR. Camera permission is requested by the OS when this opens.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _handled = false;
  String? _hint;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue == null ? null : pairingCodeFromScan(barcode.rawValue!);
      if (code != null) {
        _handled = true;
        context.pushReplacement('/consent', extra: code);
        return;
      }
    }
    setState(() => _hint = "That isn't a Family Safety pairing code");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan pairing code')),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              errorBuilder: (context, error) => FsErrorView(
                message: error.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Camera permission is off. You can enter the code instead.'
                    : 'The camera could not start. You can enter the code instead.',
                retryLabel: 'Enter code',
                onRetry: () => context.pushReplacement('/enter-code'),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_hint ?? "Point the camera at the QR code in your parent's app.", textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}
