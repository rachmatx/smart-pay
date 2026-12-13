import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_info.dart';
import '../config/app_theme.dart';
import '../services/app_settings.dart';
import '../services/connection_monitor.dart';
import 'settings/api_log_screen.dart';
import 'settings/server_settings_screen.dart';
import 'test_bill_screen.dart';

/// Tab "Saya": server & koneksi, alat uji coba, keamanan, dan info aplikasi.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppSettings.instance;
    final monitor = ConnectionMonitor.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Saya'), centerTitle: false),
      body: ListenableBuilder(
        listenable: Listenable.merge([settings, monitor]),
        builder: (context, _) {
          final active = settings.active;
          final report = monitor.report;
          final statusText = monitor.checking
              ? 'Menguji…'
              : report == null
                  ? 'Belum dites'
                  : report.ready
                      ? 'Terhubung'
                      : 'Bermasalah';
          final statusColor = monitor.checking || report == null
              ? AppTheme.textSecondary
              : report.ready
                  ? AppTheme.success
                  : AppTheme.error;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
            children: [
              _Section(
                title: 'Koneksi',
                children: [
                  ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: const Text('Server & Koneksi'),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(active.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        Row(
                          children: [
                            Icon(Icons.circle, size: 9, color: statusColor),
                            const SizedBox(width: 6),
                            Text(statusText,
                                style: TextStyle(color: statusColor, fontSize: 12)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text('· ${active.host}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(context, const ServerSettingsScreen()),
                  ),
                ],
              ),
              _Section(
                title: 'Alat uji coba',
                children: [
                  ListTile(
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: const Text('Buat tagihan uji'),
                    subtitle: const Text('Coba bayar tanpa aplikasi Sparkleen'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(context, const TestBillScreen()),
                  ),
                  ListTile(
                    leading: const Icon(Icons.terminal_rounded),
                    title: const Text('Log API'),
                    subtitle: const Text('Lihat permintaan & jawaban server'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(context, const ApiLogScreen()),
                  ),
                ],
              ),
              _Section(
                title: 'Keamanan',
                children: [
                  ListTile(
                    leading: const Icon(Icons.pin_outlined),
                    title: const Text('Ubah PIN'),
                    subtitle: Text(settings.usesDefaultPin
                        ? 'Masih memakai PIN bawaan 123456'
                        : 'PIN pribadi aktif'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showDialog(
                      context: context,
                      builder: (_) => const ChangePinDialog(),
                    ),
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint),
                    title: const Text('Sidik jari / biometrik'),
                    subtitle: const Text('Tawarkan biometrik saat konfirmasi bayar'),
                    value: settings.biometricEnabled,
                    onChanged: settings.setBiometricEnabled,
                  ),
                  if (!settings.usesDefaultPin)
                    ListTile(
                      leading: const Icon(Icons.restart_alt),
                      title: const Text('Kembalikan PIN ke bawaan'),
                      onTap: () async {
                        await settings.resetPin();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                              content: Text('PIN kembali ke 123456')));
                        }
                      },
                    ),
                ],
              ),
              _Section(
                title: 'Tentang',
                children: [
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('Smart Pay'),
                    subtitle: const Text('Versi $appVersion · Mode simulasi'),
                    onLongPress: () {
                      Clipboard.setData(const ClipboardData(text: appVersion));
                    },
                  ),
                  const ListTile(
                    leading: Icon(Icons.shield_outlined),
                    title: Text('Pembayaran simulasi'),
                    subtitle: Text(
                        'Saldo dan pembayaran hanya untuk uji coba; tidak ada uang sungguhan yang berpindah.'),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(title.toUpperCase(),
                style: const TextStyle(
                    fontSize: 12,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textSecondary)),
          ),
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

/// Dialog ubah PIN 6 digit (PIN lama → baru → ulangi).
class ChangePinDialog extends StatefulWidget {
  const ChangePinDialog({super.key});

  @override
  State<ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<ChangePinDialog> {
  final _formKey = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  InputDecoration _decoration(String label) => InputDecoration(
        labelText: label,
        counterText: '',
      );

  String? _sixDigits(String? v) =>
      (v == null || !RegExp(r'^\d{6}$').hasMatch(v)) ? 'Harus 6 angka' : null;

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await AppSettings.instance.changePin(_new.text);
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('PIN berhasil diubah')));
  }

  @override
  Widget build(BuildContext context) {
    final formatters = [FilteringTextInputFormatter.digitsOnly];
    return AlertDialog(
      title: const Text('Ubah PIN'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _old,
              obscureText: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              inputFormatters: formatters,
              decoration: _decoration('PIN lama'),
              validator: (v) =>
                  AppSettings.instance.verifyPin(v ?? '') ? null : 'PIN lama salah',
            ),
            TextFormField(
              controller: _new,
              obscureText: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              inputFormatters: formatters,
              decoration: _decoration('PIN baru'),
              validator: (v) {
                final base = _sixDigits(v);
                if (base != null) return base;
                if (RegExp(r'^(\d)\1{5}$').hasMatch(v!) || v == '123456') {
                  return 'PIN terlalu mudah ditebak';
                }
                return null;
              },
            ),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              inputFormatters: formatters,
              decoration: _decoration('Ulangi PIN baru'),
              validator: (v) => v == _new.text ? null : 'PIN tidak sama',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}
