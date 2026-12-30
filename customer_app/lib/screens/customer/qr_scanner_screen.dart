import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';

import '../../core/network/dio_client.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/cart_provider.dart';
import '../../providers/locale_provider.dart';
import '../../services/feature_services.dart';

/// Camera QR scanner validating opaque tokens via `/qr/resolve` with required table confirmation.
class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key});

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final MobileScannerController _scannerController = MobileScannerController();
  bool _processing = false;
  String? _error;

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _handlePayload(String raw) async {
    if (_processing || raw.trim().isEmpty) return;
    setState(() {
      _processing = true;
      _error = null;
    });
    final qrService = context.read<QrService>();
    final cart = context.read<CartProvider>();
    final s = context.read<LocaleProvider>().strings;

    try {
      final result = await qrService.resolve(raw);
      if (!mounted) return;

      if (result.requiresTableConfirmation && result.tableNumber != null) {
        final confirmed = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: Text(s.confirmTableTitle),
            content: Text(
              '${result.restaurantName}\n\nTable ${result.tableNumber} (${result.label})\n\nOrder will be placed as Dine-in for this table.',
            ),
            actions: <Widget>[
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s.confirm)),
            ],
          ),
        );
        if (confirmed != true) {
          setState(() => _processing = false);
          return;
        }
      }

      cart.setTableFromQr(qrToken: result.token, tableNumber: result.tableNumber);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.tableNumber != null
                ? 'Table ${result.tableNumber} connected — ready to order!'
                : '${result.restaurantName} connected!',
          ),
        ),
      );
      context.go('/menu');
    } catch (err) {
      if (mounted) {
        setState(() {
          _error = DioClient.extractErrorMessage(err);
          _processing = false;
        });
      }
    }
  }

  void _promptManualEntry() {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter QR Token'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'orderyar://qr/oyqr_...'),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              final text = controller.text.trim();
              Navigator.pop(ctx);
              if (text.isNotEmpty) _handlePayload(text);
            },
            child: const Text('Verify'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<LocaleProvider>().strings;
    return Scaffold(
      backgroundColor: AppTheme.espresso,
      appBar: AppBar(
        backgroundColor: AppTheme.espresso,
        foregroundColor: Colors.white,
        title: Text(s.qrTitle, style: const TextStyle(color: Colors.white)),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.keyboard_rounded),
            tooltip: 'Enter token manually',
            onPressed: _promptManualEntry,
          ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          MobileScanner(
            controller: _scannerController,
            onDetect: (capture) {
              for (final barcode in capture.barcodes) {
                final val = barcode.rawValue;
                if (val != null && val.isNotEmpty) {
                  _handlePayload(val);
                  break;
                }
              }
            },
          ),
          // Framing overlay
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppTheme.goldAccent, width: 3),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 36,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade900.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(_error!, style: const TextStyle(color: Colors.white, fontSize: 13)),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.68),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (_processing) ...<Widget>[
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.goldAccent),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Text(
                        _processing ? 'Validating QR...' : s.qrHint,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
