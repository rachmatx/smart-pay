import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/app_theme.dart';
import '../../config/server_profile.dart';
import '../../services/app_settings.dart';
import '../../services/connection_monitor.dart';
import '../../services/qr_parser.dart';
import '../../widgets/connection_report_view.dart';
import '../qr_scanner_screen.dart';
import 'api_log_screen.dart';
import 'import_config.dart';
import 'server_form_screen.dart';

/// Pengaturan server: pilih profil (Railway / LAN / USB / emulator / kustom),
/// tes koneksi, impor dari QR, bagikan, dan atur timeout.
class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key});

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  final _settings = AppSettings.instance;
  final _monitor = ConnectionMonitor.instance;

  @override
  void initState() {
    super.initState();
    if (_monitor.report == null && !_monitor.checking) _monitor.refresh();
  }

  Future<void> _edit([ServerProfile? profile]) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ServerFormScreen(profile: profile)),
    );
    if (mounted && _monitor.report == null) _monitor.refresh();
  }

  Future<void> _select(ServerProfile profile) async {
    await _settings.setActive(profile.id);
    _monitor.refresh();
  }

  Future<void> _importFromQr() async {
    final raw = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const QrScannerScreen(pickOnly: true)),
    );
    if (raw == null || !mounted) return;
    await _importRaw(raw);
  }

  Future<void> _importFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    await _importRaw(data?.text ?? '');
  }

  Future<void> _importRaw(String raw) async {
    final result = QrParser.parse(raw);
    if (result is ConfigScan) {
      await confirmImportConfig(context, result);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Bukan QR/link konfigurasi Smart Pay (smartpay://config?...).'),
        backgroundColor: AppTheme.error,
      ));
    }
  }

  Future<void> _delete(ServerProfile profile) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus server?'),
        content: Text('Profil "${profile.name}" akan dihapus dari HP ini.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: AppTheme.error)),
          ),
        ],
      ),
    );
    if (ok == true) await _settings.deleteProfile(profile.id);
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kembalikan ke bawaan?'),
        content: const Text('Semua profil server buatan sendiri akan dihapus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset')),
        ],
      ),
    );
    if (ok == true) {
      await _settings.resetProfiles();
      _monitor.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Server & Koneksi'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'clipboard':
                  _importFromClipboard();
                case 'log':
                  Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const ApiLogScreen()));
                case 'reset':
                  _reset();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'clipboard', child: Text('Impor dari teks yang disalin')),
              PopupMenuItem(value: 'log', child: Text('Log API')),
              PopupMenuItem(value: 'reset', child: Text('Kembalikan ke bawaan')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('Tambah server'),
      ),
      body: ListenableBuilder(
        listenable: Listenable.merge([_settings, _monitor]),
        builder: (context, _) {
          final active = _settings.active;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              _ActiveCard(
                profile: active,
                monitor: _monitor,
                onTest: _monitor.refresh,
                onEdit: () => _edit(active),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _importFromQr,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: const Text('Impor dari QR'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => showShareConfig(context, active),
                      icon: const Icon(Icons.qr_code_2),
                      label: const Text('Bagikan'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('Profil server',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              const Text(
                'Pilih tempat payment-api berjalan. Bisa ganti kapan saja tanpa install ulang.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
              ),
              const SizedBox(height: 8),
              RadioGroup<String>(
                groupValue: active.id,
                onChanged: (id) {
                  final p = _settings.profiles.firstWhere((p) => p.id == id);
                  _select(p);
                },
                child: Column(
                  children: [
                    for (final p in _settings.profiles)
                      Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: p.id == active.id
                                ? AppTheme.primaryColor
                                : Colors.grey.shade200,
                          ),
                        ),
                        child: ListTile(
                          leading: Radio<String>(value: p.id),
                          title: Text(p.name,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text('${p.kind.label}\n${p.baseUrl}',
                              style: const TextStyle(fontSize: 12)),
                          isThreeLine: true,
                          onTap: () => _select(p),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) {
                              switch (v) {
                                case 'edit':
                                  _edit(p);
                                case 'share':
                                  showShareConfig(context, p);
                                case 'delete':
                                  _delete(p);
                              }
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(value: 'edit', child: Text('Ubah')),
                              const PopupMenuItem(value: 'share', child: Text('Bagikan QR')),
                              if (_settings.profiles.length > 1)
                                const PopupMenuItem(value: 'delete', child: Text('Hapus')),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text('Batas waktu permintaan',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              Slider(
                value: _settings.timeoutSeconds.toDouble(),
                min: 5,
                max: 60,
                divisions: 11,
                label: '${_settings.timeoutSeconds} detik',
                onChanged: (v) => _settings.setTimeoutSeconds(v.round()),
              ),
              Text(
                '${_settings.timeoutSeconds} detik. Naikkan bila server Railway sering "tidur" lalu lambat bangun.',
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12.5),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ActiveCard extends StatelessWidget {
  const _ActiveCard({
    required this.profile,
    required this.monitor,
    required this.onTest,
    required this.onEdit,
  });

  final ServerProfile profile;
  final ConnectionMonitor monitor;
  final VoidCallback onTest;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final report = monitor.report;
    final Color color = monitor.checking || report == null
        ? AppTheme.textSecondary
        : report.ready
            ? AppTheme.success
            : AppTheme.error;
    return Card(
      elevation: 0,
      color: AppTheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.dns_rounded, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Server aktif',
                          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                      Text(profile.name,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      Text(profile.baseUrl,
                          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                    ],
                  ),
                ),
                IconButton(onPressed: onEdit, icon: const Icon(Icons.edit_outlined)),
              ],
            ),
            const Divider(height: 24),
            if (monitor.checking)
              const Row(
                children: [
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 10),
                  Text('Menguji koneksi…'),
                ],
              )
            else if (report != null)
              ConnectionReportView(report: report)
            else
              const Text('Belum dites.', style: TextStyle(color: AppTheme.textSecondary)),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: monitor.checking ? null : onTest,
                icon: const Icon(Icons.network_check),
                label: const Text('Tes Koneksi'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
