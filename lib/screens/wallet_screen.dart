import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../models/transaction.dart';
import '../services/app_settings.dart';
import '../services/payment_service.dart';
import '../utils/format.dart';

/// Tab "Dompet": saldo simulasi, isi saldo, dan ringkasan pengeluaran.
///
/// Saldo = saldo awal + total isi saldo (disimpan di HP) − pembayaran
/// berhasil di server aktif.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  List<TransactionModel> _paid = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final paid = await PaymentService()
          .fetchTransactionHistory(limit: 100, status: 'SUCCESS');
      if (!mounted) return;
      setState(() {
        _paid = paid.where((t) => t.status == 'SUCCESS').toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  double get _spent => _paid.fold(0, (sum, t) => sum + t.amount);

  Future<void> _topUp(double amount) async {
    await AppSettings.instance.addTopUp(amount);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Isi saldo ${formatRupiah(amount)} berhasil (simulasi)'),
      backgroundColor: AppTheme.success,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Dompet'), centerTitle: false),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListenableBuilder(
          listenable: settings,
          builder: (context, _) {
            final balance = settings.startBalance + settings.topUpTotal - _spent;
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      colors: [AppTheme.primaryDark, AppTheme.primaryColor],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Saldo Smart Pay',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
                      const SizedBox(height: 6),
                      _loading
                          ? const SizedBox(
                              height: 38,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: CircularProgressIndicator(color: Colors.white),
                              ),
                            )
                          : Text(formatRupiah(balance),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 30,
                                  fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text('Simulasi · ${settings.active.name}',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.75), fontSize: 12)),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text('Pengeluaran belum bisa dihitung: $_error',
                      style: const TextStyle(color: AppTheme.error, fontSize: 12.5)),
                ],
                const SizedBox(height: 20),
                const Text('Isi saldo cepat',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final v in [50000.0, 100000.0, 250000.0, 500000.0])
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 18),
                        label: Text(formatRupiah(v)),
                        onPressed: () => _topUp(v),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'Total isi saldo',
                        value: formatRupiah(settings.topUpTotal),
                        icon: Icons.south_west_rounded,
                        color: AppTheme.success,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatTile(
                        label: 'Total dibayar',
                        value: formatRupiah(_spent),
                        icon: Icons.north_east_rounded,
                        color: AppTheme.error,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text('${_paid.length} pembayaran berhasil di server ini.',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5)),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: () async {
                    await settings.resetWallet();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Saldo simulasi direset')));
                    }
                  },
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset saldo simulasi'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}
