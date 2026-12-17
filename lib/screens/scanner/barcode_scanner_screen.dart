import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../utils/helpers.dart';

/// Abre a câmara e lê o código de barras de um livro (ISBN) ou um QR code
/// de partilha. Ao encontrar um ISBN válido, fecha e devolve-o.
class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({super.key});

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  // Só os formatos que interessam: códigos de livros e QR codes.
  // Menos formatos = leitura mais rápida.
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.ean13, BarcodeFormat.qrCode],
  );

  // A câmara lê o mesmo código várias vezes por segundo:
  // isto garante que só tratamos o primeiro.
  bool _handled = false;

  // Último código lido que não era um ISBN (para avisar o utilizador)
  String? _invalidCode;

  @override
  void dispose() {
    _controller.dispose(); // liberta a câmara
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;

    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null) continue;

      final isbn = parseIsbn(raw);
      if (isbn != null) {
        _handled = true;
        Navigator.pop(context, isbn);
        return;
      }

      // Leu algo, mas não é um livro (ex.: código de um produto)
      if (raw != _invalidCode) setState(() => _invalidCode = raw);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: const Text('Scan a book'),
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on),
            tooltip: 'Flash',
            onPressed: () => _controller.toggleTorch(),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (context, error) => _ScannerError(error: error),
          ),
          // Moldura para ajudar a apontar a câmara
          Center(
            child: Container(
              width: 280,
              height: 160,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 48,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _invalidCode == null
                    ? 'Point the camera at the barcode on the back of a book, '
                    'or at a Book Tracker QR code.'
                    : 'That code is not a book ISBN. '
                    'Try the barcode on the back cover.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mensagem quando a câmara não pode ser usada (ex.: permissão recusada).
class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.error});

  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final message = error.errorCode == MobileScannerErrorCode.permissionDenied
        ? 'Camera permission was denied. Allow it in the phone settings '
        'to scan barcodes.'
        : 'The camera could not be started.';

    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography, color: Colors.white, size: 64),
              const SizedBox(height: 16),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}