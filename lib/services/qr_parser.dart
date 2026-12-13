import '../config/server_profile.dart';

/// Isi QR / teks yang dikenali Smart Pay.
sealed class ScanResult {
  const ScanResult();
}

/// Tagihan yang bisa dibayar.
class PaymentScan extends ScanResult {
  const PaymentScan(this.transactionId, {this.source});
  final String transactionId;
  final String? source;
}

/// Konfigurasi server (`smartpay://config?name=&url=&key=`).
class ConfigScan extends ScanResult {
  const ConfigScan({required this.name, required this.baseUrl, this.apiKey});
  final String name;
  final String baseUrl;
  final String? apiKey;
}

class UnknownScan extends ScanResult {
  const UnknownScan(this.raw);
  final String raw;
}

/// Mengurai isi QR dari kamera, gambar galeri, atau teks yang ditempel.
///
/// Format yang didukung:
/// - `smartpay://pay?id=<id>[&from=sparkleen]`
/// - `smartpay://config?name=..&url=..&key=..`
/// - URL apa pun yang punya parameter `id`, `transaction_id`, atau `trx`
/// - Teks "Pembayaran Nota: ID" (QR kasir lama)
/// - ID transaksi polos (UUID / kode nota)
class QrParser {
  QrParser._();

  static final _validId = RegExp(r'^[A-Za-z0-9._/\-]{1,128}$');
  static final _uuid = RegExp(
      r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}');

  static ScanResult parse(String? input) {
    final raw = input?.trim() ?? '';
    if (raw.isEmpty) return const UnknownScan('');

    final uri = Uri.tryParse(raw);
    if (uri != null && uri.scheme.isNotEmpty) {
      final scheme = uri.scheme.toLowerCase();
      final host = uri.host.toLowerCase();
      if (scheme == 'smartpay' && host == 'config') {
        return parseConfig(uri) ?? UnknownScan(raw);
      }
      for (final key in ['id', 'transaction_id', 'trx']) {
        final value = uri.queryParameters[key]?.trim();
        if (value != null && _validId.hasMatch(value)) {
          final from = uri.queryParameters['from']?.trim().toLowerCase();
          return PaymentScan(value, source: from);
        }
      }
      if (scheme == 'smartpay') return UnknownScan(raw);
    }

    final nota = RegExp(r'Pembayaran Nota:\s*([^\n]+)').firstMatch(raw);
    if (nota != null) {
      final id = nota.group(1)!.trim();
      if (_validId.hasMatch(id)) return PaymentScan(id);
    }

    if (_validId.hasMatch(raw)) return PaymentScan(raw);

    final uuid = _uuid.firstMatch(raw);
    if (uuid != null) return PaymentScan(uuid.group(0)!);

    return UnknownScan(raw);
  }

  static ConfigScan? parseConfig(Uri uri) {
    final url = uri.queryParameters['url']?.trim() ?? '';
    if (validateBaseUrl(url) != null) return null;
    final name = uri.queryParameters['name']?.trim();
    final key = uri.queryParameters['key']?.trim();
    return ConfigScan(
      name: (name == null || name.isEmpty) ? 'Server impor' : name,
      baseUrl: normalizeBaseUrl(url),
      apiKey: (key == null || key.isEmpty) ? null : key,
    );
  }
}
