import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import '../services/connection_tester.dart';

/// Daftar langkah hasil tes koneksi.
class ConnectionReportView extends StatelessWidget {
  const ConnectionReportView({super.key, required this.report});

  final ConnectionReport report;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final check in report.checks)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(_icon(check.state), color: _color(check.state), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(check.title,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(check.detail,
                          style: const TextStyle(
                              fontSize: 12.5, color: AppTheme.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static IconData _icon(CheckState state) => switch (state) {
        CheckState.ok => Icons.check_circle_rounded,
        CheckState.warning => Icons.warning_amber_rounded,
        CheckState.failed => Icons.cancel_rounded,
        CheckState.skipped => Icons.remove_circle_outline,
      };

  static Color _color(CheckState state) => switch (state) {
        CheckState.ok => AppTheme.success,
        CheckState.warning => AppTheme.warning,
        CheckState.failed => AppTheme.error,
        CheckState.skipped => AppTheme.textSecondary,
      };
}
