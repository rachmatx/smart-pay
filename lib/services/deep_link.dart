/// Deep link pembayaran: `smartpay://pay?id=<ID transaksi>&from=sparkleen`.
///
/// Dipakai aplikasi lain (mis. Sparkleen) untuk membuka tagihan langsung
/// di layar konfirmasi. Link hanya membuka tagihan; pembayaran tetap
/// membutuhkan PIN/biometrik pengguna.
class PaymentLink {
  const PaymentLink({required this.transactionId, this.source});

  final String transactionId;

  /// Aplikasi asal (mis. `sparkleen`), dipakai untuk tombol "Kembali ke ...".
  final String? source;

  static const scheme = 'smartpay';
  static const host = 'pay';

  static final _validId = RegExp(r'^[A-Za-z0-9._/\-]{1,128}$');
  static final _validSource = RegExp(r'^[a-z]{1,32}$');

  /// Mengembalikan `null` untuk link yang bukan link pembayaran valid.
  static PaymentLink? parse(Uri uri) {
    if (uri.scheme.toLowerCase() != scheme || uri.host.toLowerCase() != host) {
      return null;
    }
    final id = uri.queryParameters['id']?.trim() ?? '';
    if (!_validId.hasMatch(id)) return null;
    final from = uri.queryParameters['from']?.trim().toLowerCase();
    return PaymentLink(
      transactionId: id,
      source: from != null && _validSource.hasMatch(from) ? from : null,
    );
  }

  /// Nama tampilan aplikasi asal untuk tombol kembali.
  String? get sourceLabel => switch (source) {
        'sparkleen' => 'Sparkleen',
        _ => null,
      };
}

/// Menyimpan asal link aktif agar layar status bisa menawarkan kembali
/// ke aplikasi pemanggil, tanpa harus meneruskan state lewat setiap layar.
class DeepLinkSession {
  DeepLinkSession._();

  static String? returnLabel;

  static void clear() => returnLabel = null;
}
