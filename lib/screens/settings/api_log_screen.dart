import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/app_theme.dart';
import '../../services/api_client.dart';

/// Catatan permintaan HTTP terakhir (maks. 100) untuk debugging uji coba.
/// API key tidak pernah ditampilkan atau dicatat.
class ApiLogScreen extends StatelessWidget {
  const ApiLogScreen({super.key});

  String _time(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final log = ApiLog.instance;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Log API'),
        actions: [
          IconButton(
            tooltip: 'Salin semua',
            icon: const Icon(Icons.copy_all),
            onPressed: () {
              final text = log.entries
                  .map((e) =>
                      '${_time(e.time)} ${e.method} ${e.url} -> ${e.statusCode ?? e.error} (${e.durationMs ?? '-'} ms)\n${e.responseSnippet ?? ''}')
                  .join('\n\n');
              Clipboard.setData(ClipboardData(text: text));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Log disalin')));
            },
          ),
          IconButton(
            tooltip: 'Bersihkan',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: log.clear,
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: log,
        builder: (context, _) {
          final entries = log.entries;
          if (entries.isEmpty) {
            return const Center(
              child: Text('Belum ada permintaan.',
                  style: TextStyle(color: AppTheme.textSecondary)),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final e = entries[i];
              final color = e.ok ? AppTheme.success : AppTheme.error;
              return Card(
                elevation: 0,
                child: ExpansionTile(
                  shape: const Border(),
                  leading: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      e.statusCode?.toString() ?? 'ERR',
                      style: TextStyle(color: color, fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text('${e.method} ${Uri.tryParse(e.url)?.path ?? e.url}',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      '${_time(e.time)} · ${e.durationMs ?? '-'} ms · ${Uri.tryParse(e.url)?.authority ?? ''}',
                      style: const TextStyle(fontSize: 12)),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(e.url, style: const TextStyle(fontSize: 12)),
                    if (e.error != null) ...[
                      const SizedBox(height: 6),
                      SelectableText(e.error!,
                          style: const TextStyle(fontSize: 12, color: AppTheme.error)),
                    ],
                    if (e.responseSnippet != null) ...[
                      const SizedBox(height: 6),
                      SelectableText(e.responseSnippet!,
                          style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
