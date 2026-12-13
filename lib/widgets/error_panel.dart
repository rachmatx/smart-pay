import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../screens/settings/server_settings_screen.dart';
import '../services/api_client.dart';
import '../services/app_settings.dart';
import 'primary_button.dart';

/// Tampilan error yang menjelaskan masalah dan menawarkan jalan keluar:
/// coba lagi, dan bila masalahnya konfigurasi, buka Server & Koneksi.
class ErrorPanel extends StatelessWidget {
  const ErrorPanel({
    super.key,
    required this.error,
    required this.onRetry,
    this.title,
  });

  final Object error;
  final VoidCallback onRetry;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final api = error is ApiException ? error as ApiException : null;
    final showSettings = api?.isConfigProblem ?? false;
    final server = AppSettings.instance.active;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          api?.kind == ApiErrorKind.network || api?.kind == ApiErrorKind.timeout
              ? Icons.wifi_off_rounded
              : Icons.error_outline_rounded,
          size: 56,
          color: AppTheme.error,
        ),
        const SizedBox(height: 16),
        if (title != null) ...[
          Text(title!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
        ],
        Text(friendlyError(error), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Text(
          'Server: ${server.name} · ${server.host}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 24),
        PrimaryButton(label: 'Coba Lagi', onPressed: onRetry),
        if (showSettings) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ServerSettingsScreen()),
              );
              onRetry();
            },
            icon: const Icon(Icons.settings_ethernet),
            label: const Text('Periksa Server & Koneksi'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ],
      ],
    );
  }
}
