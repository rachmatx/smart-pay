import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config/app_theme.dart';
import '../models/transaction.dart';
import '../services/app_settings.dart';
import '../services/payment_service.dart';
import '../utils/format.dart';
import '../widgets/amount_input.dart';
import '../widgets/error_panel.dart';
import 'payment_confirmation_screen.dart';

/// Membuat tagihan uji langsung di payment-api aktif, lalu menampilkan QR,
/// ID, dan tombol bayar. Berguna untuk mencoba alur bayar tanpa Sparkleen,
/// atau menguji fitur "scan dari galeri" dengan screenshot QR ini.
class TestBillScreen extends StatefulWidget {
  const TestBillScreen({super.key});

  @override
  State<TestBillScreen> createState() => _TestBillScreenState();
}

class _TestBillScreenState extends State<TestBillScreen> {
  final _amount = TextEditingController(text: '25.000');
  String _method = 'QRIS';
  bool _loading = false;
  Object? _error;
  TransactionModel? _bill;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double get _value =>
      double.tryParse(_amount.text.replaceAll('.', '')) ?? 0;

  Future<void> _create() async {
    if (_value < 1) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Nominal minimal Rp 1'),
        backgroundColor: AppTheme.error,
      ));
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bill = await PaymentService()
          .createTestBill(amount: _value, method: _method);
      if (!mounted) return;
      setState(() {
        _bill = bill;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _cancel(TransactionModel bill) async {
    try {
      await PaymentService().cancelTransaction(transactionId: bill.transactionId);
      if (!mounted) return;
      setState(() => _bill = null);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Tagihan uji dibatalkan')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(e.toString()),
        backgroundColor: AppTheme.error,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bill = _bill;
    return Scaffold(
      appBar: AppBar(title: const Text('Buat Tagihan Uji')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (bill == null) ..._buildForm() else ..._buildBill(bill),
        ],
      ),
    );
  }

  List<Widget> _buildForm() => [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.primaryLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Tagihan dibuat di server "${AppSettings.instance.active.name}" '
            'dengan kode UJI-SMARTPAY-xxxx. Ini simulasi: tidak ada uang sungguhan, '
            'dan Sparkleen Laundry akan mengabaikan pembayaran ini.',
            style: const TextStyle(fontSize: 12.5, color: AppTheme.primaryDark),
          ),
        ),
        const SizedBox(height: 24),
        const Text('Nominal', textAlign: TextAlign.center),
        AmountInput(controller: _amount),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final v in [10000, 25000, 50000, 100000])
              ActionChip(
                label: Text(formatRupiah(v)),
                onPressed: () => _amount.text = formatRupiah(v, withSymbol: false),
              ),
          ],
        ),
        const SizedBox(height: 20),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'QRIS', label: Text('QRIS'), icon: Icon(Icons.qr_code)),
            ButtonSegment(
                value: 'BANK_TRANSFER',
                label: Text('Transfer'),
                icon: Icon(Icons.account_balance)),
          ],
          selected: {_method},
          onSelectionChanged: (v) => setState(() => _method = v.first),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _loading ? null : _create,
          icon: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.receipt_long),
          label: const Text('Buat Tagihan'),
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        ),
        if (_error != null) ...[
          const SizedBox(height: 24),
          ErrorPanel(error: _error!, onRetry: _create),
        ],
      ];

  List<Widget> _buildBill(TransactionModel bill) {
    final link = 'smartpay://pay?id=${bill.transactionId}';
    return [
      Center(
        child: Text(formatRupiah(bill.amount),
            style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 4),
      Center(
        child: Text(
          'Berlaku sampai ${formatWib(bill.expiredAt)}',
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
      ),
      const SizedBox(height: 20),
      Center(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16),
            ],
          ),
          child: QrImageView(data: link, size: 220),
        ),
      ),
      const SizedBox(height: 12),
      const Text(
        'Screenshot QR ini lalu coba "Dari Galeri" di layar Scan, atau scan dari HP lain.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
      ),
      const SizedBox(height: 16),
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('ID transaksi', style: TextStyle(fontSize: 12)),
        subtitle: SelectableText(bill.transactionId,
            style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
        trailing: IconButton(
          tooltip: 'Salin ID',
          icon: const Icon(Icons.copy),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: bill.transactionId));
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: Text('ID disalin')));
          },
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => PaymentConfirmationScreen(transaction: bill)),
        ),
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
        child: const Text('Bayar Sekarang'),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => _cancel(bill),
              child: const Text('Batalkan tagihan'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: () => setState(() => _bill = null),
              child: const Text('Buat lagi'),
            ),
          ),
        ],
      ),
    ];
  }
}
