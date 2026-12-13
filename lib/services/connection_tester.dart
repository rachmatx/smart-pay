import '../config/server_profile.dart';
import 'api_client.dart';

enum CheckState { ok, warning, failed, skipped }

class ConnectionCheck {
  const ConnectionCheck(this.title, this.state, this.detail);
  final String title;
  final CheckState state;
  final String detail;
}

class ConnectionReport {
  const ConnectionReport(this.profile, this.checks, {this.latencyMs, this.merchantName, this.serverVersion});

  final ServerProfile profile;
  final List<ConnectionCheck> checks;
  final int? latencyMs;
  final String? merchantName;
  final String? serverVersion;

  /// Siap dipakai untuk bayar: tidak ada langkah yang gagal.
  bool get ready => checks.every((c) => c.state != CheckState.failed);

  String get summary {
    if (!ready) {
      return checks.firstWhere((c) => c.state == CheckState.failed).detail;
    }
    final warn = checks.where((c) => c.state == CheckState.warning);
    if (warn.isNotEmpty) return 'Terhubung dengan catatan: ${warn.first.detail}';
    return 'Terhubung ke ${merchantName ?? 'payment-api'}'
        '${latencyMs != null ? ' · $latencyMs ms' : ''}';
  }
}

/// Menguji profil server langkah demi langkah:
/// 1. server bisa dihubungi (`/health`),
/// 2. server adalah payment-api,
/// 3. API key diterima (`/api/ping`, fallback `/api/transactions`),
/// 4. kunci tanda tangan webhook terpasang (dibutuhkan cek status & bayar).
class ConnectionTester {
  ConnectionTester({ApiClient Function(ServerProfile profile)? clientFor})
      : _clientFor = clientFor ??
            ((p) => ApiClient(baseUrl: p.baseUrl, apiKey: p.apiKey));

  final ApiClient Function(ServerProfile profile) _clientFor;

  Future<ConnectionReport> run(ServerProfile profile) async {
    final checks = <ConnectionCheck>[];
    final urlError = validateBaseUrl(profile.baseUrl);
    if (urlError != null) {
      return ConnectionReport(profile, [ConnectionCheck('Alamat server', CheckState.failed, urlError)]);
    }
    final api = _clientFor(profile);
    int? latency;
    String? version;

    // 1 + 2. Health.
    try {
      final health = await api.send('GET', '/health', auth: false);
      latency = health.durationMs;
      final json = health.json;
      final isPaymentApi = health.statusCode == 200 && json?['status'] == 'OK';
      if (isPaymentApi) {
        version = json?['version']?.toString();
        checks.add(ConnectionCheck('Server dapat dihubungi', CheckState.ok,
            '${api.host} menjawab dalam ${health.durationMs} ms'));
        checks.add(ConnectionCheck('Server payment-api', CheckState.ok,
            'Mode ${json?['mode'] ?? 'SIMULATION'}${version != null ? ' · v$version' : ''}'));
      } else {
        final err = api.describeError(health, action: 'Cek server');
        checks.add(ConnectionCheck('Server dapat dihubungi', CheckState.ok,
            '${api.host} menjawab HTTP ${health.statusCode}'));
        checks.add(ConnectionCheck('Server payment-api', CheckState.failed,
            health.statusCode == 200
                ? 'Alamat ini bukan payment-api (tidak ada /health yang dikenal).'
                : err.message));
        return ConnectionReport(profile, checks, latencyMs: latency);
      }
    } on ApiException catch (e) {
      checks.add(ConnectionCheck('Server dapat dihubungi', CheckState.failed, e.message));
      return ConnectionReport(profile, checks);
    }

    // 3 + 4. API key dan kesiapan tanda tangan.
    if (profile.apiKey.trim().isEmpty) {
      checks.add(const ConnectionCheck('API key', CheckState.failed, 'API key belum diisi.'));
      return ConnectionReport(profile, checks, latencyMs: latency, serverVersion: version);
    }
    String? merchant;
    try {
      final ping = await api.send('GET', '/api/ping');
      if (ping.statusCode == 200 && ping.json?['data'] is Map) {
        final data = Map<String, dynamic>.from(ping.json!['data'] as Map);
        final m = data['merchant'];
        merchant = m is Map ? m['name']?.toString() : null;
        checks.add(ConnectionCheck('API key diterima', CheckState.ok,
            'Merchant: ${merchant ?? '-'}'));
        final signing = data['callback_signing'] == true;
        checks.add(ConnectionCheck(
          'Siap cek status & bayar',
          signing ? CheckState.ok : CheckState.failed,
          signing
              ? 'PAYMENT_WEBHOOK_SECRET sudah diisi di server.'
              : 'Server belum punya PAYMENT_WEBHOOK_SECRET, jadi cek status & bayar akan ditolak (503).',
        ));
        if (signing && data['callback_url_set'] != true) {
          checks.add(const ConnectionCheck('Webhook ke Laundry', CheckState.warning,
              'CALLBACK_URL kosong: pembayaran tidak dikabarkan ke Sparkleen Laundry.'));
        }
      } else if (ping.statusCode == 404) {
        // Server versi lama tanpa /api/ping: uji key lewat daftar transaksi.
        final list = await api.send('GET', '/api/transactions', query: {'limit': '1'});
        if (list.statusCode == 200) {
          checks.add(const ConnectionCheck('API key diterima', CheckState.ok, 'Server versi lama (tanpa /api/ping).'));
          checks.add(const ConnectionCheck('Siap cek status & bayar', CheckState.warning,
              'Tidak bisa dipastikan di server versi lama. Update payment-api untuk tes lengkap.'));
        } else {
          checks.add(ConnectionCheck('API key diterima', CheckState.failed,
              api.describeError(list, action: 'Cek API key').message));
        }
      } else {
        checks.add(ConnectionCheck('API key diterima', CheckState.failed,
            api.describeError(ping, action: 'Cek API key').message));
      }
    } on ApiException catch (e) {
      checks.add(ConnectionCheck('API key diterima', CheckState.failed, e.message));
    }

    if (!profile.isHttps && profile.kind == ServerKind.railway) {
      checks.add(const ConnectionCheck('Keamanan', CheckState.warning,
          'Server online sebaiknya memakai https://.'));
    }
    return ConnectionReport(profile, checks,
        latencyMs: latency, merchantName: merchant, serverVersion: version);
  }
}
