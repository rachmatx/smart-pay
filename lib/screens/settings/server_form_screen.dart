import 'package:flutter/material.dart';

import '../../config/app_theme.dart';
import '../../config/server_profile.dart';
import '../../services/app_settings.dart';
import '../../services/connection_monitor.dart';
import '../../services/connection_tester.dart';
import '../../widgets/connection_report_view.dart';

/// Tambah / ubah profil server, dengan tes koneksi sebelum disimpan.
class ServerFormScreen extends StatefulWidget {
  const ServerFormScreen({super.key, this.profile});

  /// `null` untuk profil baru.
  final ServerProfile? profile;

  @override
  State<ServerFormScreen> createState() => _ServerFormScreenState();
}

class _ServerFormScreenState extends State<ServerFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _url;
  late final TextEditingController _key;
  late ServerKind _kind;
  bool _showKey = false;
  bool _testing = false;
  ConnectionReport? _report;

  bool get _isNew => widget.profile == null;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _name = TextEditingController(text: p?.name ?? '');
    _url = TextEditingController(text: p?.baseUrl ?? 'http://192.168.1.10:3000');
    _key = TextEditingController(
        text: p?.apiKey ?? AppSettings.instance.active.apiKey);
    _kind = p?.kind ?? ServerKind.lan;
    for (final c in [_url, _key]) {
      c.addListener(() {
        if (_report != null) setState(() => _report = null);
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  ServerProfile _draft() => ServerProfile(
        id: widget.profile?.id ?? AppSettings.newProfileId(),
        name: _name.text.trim().isEmpty ? _kind.label : _name.text.trim(),
        baseUrl: normalizeBaseUrl(_url.text),
        apiKey: _key.text.trim(),
        kind: _kind,
      );

  void _applyKindTemplate(ServerKind kind) {
    setState(() => _kind = kind);
    final template = switch (kind) {
      ServerKind.emulator => 'http://10.0.2.2:3000',
      ServerKind.usb || ServerKind.device => 'http://127.0.0.1:3000',
      ServerKind.lan => 'http://192.168.1.10:3000',
      ServerKind.railway => 'https://',
      ServerKind.custom => null,
    };
    if (template != null && (_url.text.trim().isEmpty || _isNew)) {
      _url.text = template;
    }
  }

  Future<void> _test() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _testing = true;
      _report = null;
    });
    final report = await ConnectionTester().run(_draft());
    if (!mounted) return;
    setState(() {
      _testing = false;
      _report = report;
    });
  }

  Future<void> _save({required bool activate}) async {
    if (!_formKey.currentState!.validate()) return;
    final saved = await AppSettings.instance
        .upsertProfile(_draft(), activate: activate);
    final report = _report;
    if (report != null) {
      ConnectionMonitor.instance.record(
          ConnectionReport(saved, report.checks,
              latencyMs: report.latencyMs,
              merchantName: report.merchantName,
              serverVersion: report.serverVersion));
    }
    if (!mounted) return;
    Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final isActive = widget.profile?.id == AppSettings.instance.activeId;
    return Scaffold(
      appBar: AppBar(title: Text(_isNew ? 'Tambah Server' : 'Ubah Server')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Jenis koneksi',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final kind in ServerKind.values)
                  ChoiceChip(
                    label: Text(kind.label),
                    selected: _kind == kind,
                    onSelected: (_) => _applyKindTemplate(kind),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            _Hint(text: ServerPresets.hint(_kind)),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Nama profil',
                hintText: 'mis. Laptop kos, Railway produksi',
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'URL server payment-api',
                hintText: 'https://xxx.up.railway.app atau http://192.168.1.5:3000',
                helperText:
                    'Boleh tempel PAYMENT_API_URL lengkap; /api/transactions dibuang otomatis.',
                helperMaxLines: 2,
              ),
              validator: (v) => validateBaseUrl(v ?? ''),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _key,
              obscureText: !_showKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'API key merchant',
                helperText: 'Harus sama dengan PAYMENT_API_KEY di Sparkleen Laundry.',
                helperMaxLines: 2,
                suffixIcon: IconButton(
                  tooltip: _showKey ? 'Sembunyikan' : 'Tampilkan',
                  icon: Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _showKey = !_showKey),
                ),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'API key wajib diisi' : null,
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _testing ? null : _test,
              icon: _testing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.network_check),
              label: Text(_testing ? 'Menguji…' : 'Tes Koneksi'),
              style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
            if (_report != null) ...[
              const SizedBox(height: 12),
              Card(
                elevation: 0,
                color: (_report!.ready ? AppTheme.success : AppTheme.error)
                    .withValues(alpha: 0.06),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: ConnectionReportView(report: _report!),
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => _save(activate: true),
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16)),
              child: Text(isActive ? 'Simpan' : 'Simpan & Gunakan'),
            ),
            if (!isActive) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => _save(activate: false),
                child: const Text('Simpan saja'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.primaryLight,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lightbulb_outline,
              size: 18, color: AppTheme.primaryDark),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text,
                  style: const TextStyle(
                      fontSize: 12.5, color: AppTheme.primaryDark))),
        ],
      ),
    );
  }
}
