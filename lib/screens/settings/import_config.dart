import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../config/app_theme.dart';
import '../../config/server_profile.dart';
import '../../services/app_settings.dart';
import '../../services/connection_monitor.dart';
import '../../services/qr_parser.dart';

/// Minta konfirmasi lalu simpan konfigurasi server dari QR / link.
///
/// Selalu ditanyakan dulu: link `smartpay://config` bisa datang dari mana
/// saja, jadi pengguna harus melihat server tujuan sebelum dipakai.
Future<bool> confirmImportConfig(BuildContext context, ConfigScan config) async {
  final apiKey = config.apiKey ?? AppSettings.instance.active.apiKey;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Gunakan server ini?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(config.name, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          SelectableText(config.baseUrl),
          const SizedBox(height: 8),
          Text(
            config.apiKey != null
                ? 'API key ikut diimpor.'
                : 'API key tidak ada di QR; memakai API key profil aktif.',
            style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 8),
          const Text(
            'Hanya impor dari sumber yang Anda percaya. Semua pembayaran akan dikirim ke server ini.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.warning),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Simpan & Gunakan')),
      ],
    ),
  );
  if (ok != true) return false;

  final settings = AppSettings.instance;
  final existing = settings.profiles
      .where((p) => p.baseUrl == config.baseUrl)
      .cast<ServerProfile?>()
      .firstWhere((_) => true, orElse: () => null);
  final kind = _guessKind(config.baseUrl);
  await settings.upsertProfile(
    ServerProfile(
      id: existing?.id ?? AppSettings.newProfileId(),
      name: config.name,
      baseUrl: config.baseUrl,
      apiKey: apiKey,
      kind: existing?.kind ?? kind,
    ),
    activate: true,
  );
  final report = await ConnectionMonitor.instance.refresh();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(report.ready
          ? 'Server "${config.name}" aktif. ${report.summary}'
          : 'Server disimpan, tapi tes koneksi gagal: ${report.summary}'),
      backgroundColor: report.ready ? AppTheme.success : AppTheme.error,
    ));
  }
  return true;
}

ServerKind _guessKind(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  if (host == '10.0.2.2') return ServerKind.emulator;
  if (host == '127.0.0.1' || host == 'localhost') return ServerKind.usb;
  if (RegExp(r'^(192\.168|10\.|172\.(1[6-9]|2\d|3[01]))').hasMatch(host)) {
    return ServerKind.lan;
  }
  if (host.contains('railway.app')) return ServerKind.railway;
  return ServerKind.custom;
}

/// Tampilkan QR konfigurasi profil agar HP lain bisa ikut memakai server ini.
Future<void> showShareConfig(BuildContext context, ServerProfile profile) {
  final link = profile.toConfigLink().toString();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Bagikan "${profile.name}"',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text(
              'Scan dari Smart Pay lain: Saya > Server & Koneksi > Impor dari QR.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: link, size: 220),
            ),
            const SizedBox(height: 12),
            const Text(
              'QR ini berisi API key. Jangan dibagikan ke orang lain.',
              style: TextStyle(color: AppTheme.warning, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: link));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Link konfigurasi disalin')));
              },
              icon: const Icon(Icons.copy),
              label: const Text('Salin link'),
            ),
          ],
        ),
      ),
    ),
  );
}
