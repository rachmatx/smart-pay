import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_theme.dart';
import '../models/transaction.dart';
import '../services/api_client.dart';
import '../services/payment_service.dart';
import '../utils/format.dart';
import '../widgets/error_panel.dart';
import '../widgets/status_badge.dart';
import 'payment_confirmation_screen.dart';

/// Riwayat transaksi dari server aktif, dengan filter status, tarik untuk
/// muat ulang, dan detail per transaksi (salin ID, bayar, batalkan).
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const _filters = {
    null: 'Semua',
    'PENDING': 'Menunggu',
    'SUCCESS': 'Berhasil',
    'CANCELLED': 'Dibatalkan',
    'EXPIRED': 'Kedaluwarsa',
  };

  List<TransactionModel> _transactions = [];
  bool _isLoading = true;
  Object? _error;
  String? _filter;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    setState(() {
      _isLoading = _transactions.isEmpty;
      _error = null;
    });
    try {
      final data = await PaymentService().fetchTransactionHistory(limit: 100);
      if (!mounted) return;
      setState(() {
        _transactions = data;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _isLoading = false;
      });
    }
  }

  List<TransactionModel> get _visible => _filter == null
      ? _transactions
      : _transactions.where((t) => _effectiveStatus(t) == _filter).toList();

  /// Server lama tidak menandai EXPIRED; hitung dari expired_at bila ada.
  static String _effectiveStatus(TransactionModel t) {
    if (t.status == 'PENDING' &&
        t.expiredAt != null &&
        t.expiredAt!.isBefore(DateTime.now())) {
      return 'EXPIRED';
    }
    return t.status;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(title: const Text('Riwayat Transaksi'), centerTitle: false),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final entry in _filters.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(entry.value),
                      selected: _filter == entry.key,
                      onSelected: (_) => setState(() => _filter = entry.key),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _transactions.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ErrorPanel(
            title: 'Riwayat belum bisa dimuat',
            error: _error!,
            onRetry: _fetchHistory,
          ),
        ),
      );
    }
    final items = _visible;
    return RefreshIndicator(
      onRefresh: _fetchHistory,
      child: items.isEmpty
          ? ListView(
              children: const [
                SizedBox(height: 120),
                Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Center(
                  child: Text('Belum ada transaksi di sini',
                      style: TextStyle(color: Colors.grey)),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final tx = items[index];
                final status = _effectiveStatus(tx);
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  elevation: 0,
                  child: ListTile(
                    onTap: () => _showDetail(tx),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.primaryLight,
                      child: Icon(
                        tx.method == 'QRIS' ? Icons.qr_code : Icons.account_balance,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                    title: Text(
                      tx.customerRef ??
                          (tx.method == 'QRIS' ? 'Pembayaran QRIS' : 'Transfer Bank'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(formatWib(tx.createdAt),
                        style: const TextStyle(fontSize: 12)),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(formatRupiah(tx.amount),
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        StatusBadge(status: status, compact: true),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _showDetail(TransactionModel tx) async {
    final status = _effectiveStatus(tx);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(formatRupiah(tx.amount),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Center(child: StatusBadge(status: status)),
              const SizedBox(height: 16),
              _row('Metode', tx.method == 'QRIS' ? 'QRIS' : 'Transfer bank'),
              if (tx.customerRef != null) _row('Referensi', tx.customerRef!),
              _row('Dibuat', formatWib(tx.createdAt)),
              if (tx.paidAt != null) _row('Dibayar', formatWib(tx.paidAt)),
              if (tx.expiredAt != null && status == 'PENDING')
                _row('Berlaku sampai', formatWib(tx.expiredAt)),
              const SizedBox(height: 4),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('ID transaksi', style: TextStyle(fontSize: 12)),
                subtitle: SelectableText(tx.transactionId,
                    style: const TextStyle(color: AppTheme.textPrimary)),
                trailing: IconButton(
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: tx.transactionId));
                    Navigator.pop(ctx, 'copied');
                  },
                ),
              ),
              if (status == 'PENDING') ...[
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, 'pay'),
                  child: const Text('Bayar sekarang'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'cancel'),
                  child: const Text('Batalkan tagihan',
                      style: TextStyle(color: AppTheme.error)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'copied':
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('ID transaksi disalin')));
      case 'pay':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => PaymentConfirmationScreen(transaction: tx)),
        );
        _fetchHistory();
      case 'cancel':
        try {
          await PaymentService().cancelTransaction(transactionId: tx.transactionId);
          _fetchHistory();
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(friendlyError(e)),
            backgroundColor: AppTheme.error,
          ));
        }
    }
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
                child: Text(label,
                    style: const TextStyle(color: AppTheme.textSecondary))),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}
