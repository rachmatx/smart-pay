import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/transaction.dart';
import '../services/payment_service.dart';
import '../widgets/primary_button.dart';
import 'payment_confirmation_screen.dart';

/// Layar perantara saat Smart Pay dibuka lewat link `smartpay://pay`.
///
/// Mengecek tagihan ke server, lalu meneruskan ke layar konfirmasi yang
/// sama dengan alur scan QR / input ID manual.
class DeepLinkPaymentScreen extends StatefulWidget {
  const DeepLinkPaymentScreen({
    super.key,
    required this.transactionId,
    this.loadTransaction,
  });

  final String transactionId;

  /// Untuk pengujian; default memakai [PaymentService.checkStatus].
  final Future<TransactionModel> Function(String id)? loadTransaction;

  @override
  State<DeepLinkPaymentScreen> createState() => _DeepLinkPaymentScreenState();
}

class _DeepLinkPaymentScreenState extends State<DeepLinkPaymentScreen> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final load = widget.loadTransaction ??
          (id) => PaymentService().checkStatus(transactionId: id);
      final transaction = await load(widget.transactionId);
      if (!mounted) return;
      if (transaction.status != 'PENDING') {
        throw Exception(
          transaction.status == 'SUCCESS'
              ? 'Tagihan ini sudah lunas.'
              : 'Tagihan tidak dapat dibayar (status: ${transaction.status}).',
        );
      }
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PaymentConfirmationScreen(transaction: transaction),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Memuat Tagihan'),
        backgroundColor: Colors.transparent,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: error == null
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Mengecek tagihan…'),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 56,
                      color: AppTheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(error, textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    PrimaryButton(label: 'Coba Lagi', onPressed: _load),
                  ],
                ),
        ),
      ),
    );
  }
}
