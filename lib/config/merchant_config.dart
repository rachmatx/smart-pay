import '../services/app_settings.dart';

/// Konfigurasi merchant aktif untuk koneksi ke backend payment-api.
///
/// Nilainya tidak lagi di-hardcode: URL dan API key dibaca dari profil
/// server yang dipilih di **Saya > Server & Koneksi** (lihat [AppSettings]).
class MerchantConfig {
  MerchantConfig._internal();

  static final MerchantConfig _instance = MerchantConfig._internal();

  static MerchantConfig get instance => _instance;

  /// Base URL payment-api aktif, tanpa garis miring di akhir.
  String get baseUrl => AppSettings.instance.active.baseUrl;

  /// API key merchant aktif (harus sama dengan PAYMENT_API_KEY di Laundry).
  String get apiKey => AppSettings.instance.active.apiKey;

  Duration get timeout => AppSettings.instance.timeout;
}
