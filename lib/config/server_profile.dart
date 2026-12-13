import 'dart:convert';

/// Satu konfigurasi server payment-api yang bisa dipilih di aplikasi.
///
/// Smart Pay bisa menyimpan banyak profil (Railway, laptop via WiFi,
/// emulator, HP sendiri, dll) dan berpindah tanpa build ulang APK.
class ServerProfile {
  const ServerProfile({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.apiKey,
    this.kind = ServerKind.custom,
  });

  final String id;
  final String name;
  final String baseUrl;
  final String apiKey;
  final ServerKind kind;

  ServerProfile copyWith({
    String? name,
    String? baseUrl,
    String? apiKey,
    ServerKind? kind,
  }) =>
      ServerProfile(
        id: id,
        name: name ?? this.name,
        baseUrl: baseUrl ?? this.baseUrl,
        apiKey: apiKey ?? this.apiKey,
        kind: kind ?? this.kind,
      );

  /// Host yang ditampilkan ke pengguna (tanpa skema).
  String get host {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || uri.host.isEmpty) return baseUrl;
    return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
  }

  bool get isHttps => baseUrl.startsWith('https://');

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'base_url': baseUrl,
        'api_key': apiKey,
        'kind': kind.name,
      };

  factory ServerProfile.fromJson(Map<String, dynamic> json) => ServerProfile(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Server',
        baseUrl: normalizeBaseUrl(json['base_url']?.toString() ?? ''),
        apiKey: json['api_key']?.toString() ?? '',
        kind: ServerKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => ServerKind.custom,
        ),
      );

  static String encodeList(List<ServerProfile> list) =>
      jsonEncode(list.map((p) => p.toJson()).toList());

  static List<ServerProfile> decodeList(String raw) {
    try {
      final data = jsonDecode(raw);
      if (data is! List) return [];
      return data
          .whereType<Map>()
          .map((m) => ServerProfile.fromJson(Map<String, dynamic>.from(m)))
          .where((p) => p.id.isNotEmpty)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Link konfigurasi untuk dibagikan lewat QR:
  /// `smartpay://config?name=..&url=..&key=..`.
  Uri toConfigLink() => Uri(
        scheme: 'smartpay',
        host: 'config',
        queryParameters: {'name': name, 'url': baseUrl, 'key': apiKey},
      );
}

/// Jenis profil; menentukan ikon dan petunjuk di layar pengaturan.
enum ServerKind {
  railway('Online (Railway / cloud)'),
  lan('Laptop/PC satu WiFi'),
  emulator('Emulator Android'),
  usb('HP via kabel USB (adb reverse)'),
  device('Server di HP ini (Termux)'),
  custom('Kustom');

  const ServerKind(this.label);
  final String label;
}

/// Merapikan URL yang diketik/ditempel pengguna:
/// - tambah `http://` bila skema tidak ada (`https://` untuk domain publik),
/// - buang garis miring di akhir,
/// - buang akhiran `/api/transactions` (format `PAYMENT_API_URL` di Laundry).
String normalizeBaseUrl(String input) {
  var url = input.trim();
  if (url.isEmpty) return url;
  if (!url.contains('://')) {
    final hostPart = url.split('/').first.split(':').first;
    final local = _looksLocal(hostPart);
    url = '${local ? 'http' : 'https'}://$url';
  }
  url = url.replaceAll(RegExp(r'/+$'), '');
  for (final suffix in ['/api/transactions', '/api', '/health']) {
    if (url.toLowerCase().endsWith(suffix)) {
      url = url.substring(0, url.length - suffix.length);
    }
  }
  return url.replaceAll(RegExp(r'/+$'), '');
}

bool _looksLocal(String host) {
  if (host == 'localhost') return true;
  if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host)) return true;
  return host.endsWith('.local') || host.endsWith('.lan');
}

/// Mengembalikan pesan kesalahan bila URL tidak bisa dipakai, atau null.
String? validateBaseUrl(String input) {
  final url = normalizeBaseUrl(input);
  if (url.isEmpty) return 'URL server wajib diisi';
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
    return 'URL harus diawali http:// atau https://';
  }
  if (uri.host.isEmpty) return 'Host tidak valid';
  return null;
}

/// Profil bawaan. Railway memakai URL & key lama agar perilaku awal sama.
class ServerPresets {
  ServerPresets._();

  static const railwayUrl = 'https://payment-api-production-ba66.up.railway.app';
  static const defaultApiKey = 'my-super-secret-key-123';

  static List<ServerProfile> defaults() => const [
        ServerProfile(
          id: 'railway',
          name: 'Railway (online)',
          baseUrl: railwayUrl,
          apiKey: defaultApiKey,
          kind: ServerKind.railway,
        ),
        ServerProfile(
          id: 'lan',
          name: 'Laptop via WiFi',
          baseUrl: 'http://192.168.1.10:3000',
          apiKey: defaultApiKey,
          kind: ServerKind.lan,
        ),
        ServerProfile(
          id: 'usb',
          name: 'HP via USB',
          baseUrl: 'http://127.0.0.1:3000',
          apiKey: defaultApiKey,
          kind: ServerKind.usb,
        ),
        ServerProfile(
          id: 'emulator',
          name: 'Emulator Android',
          baseUrl: 'http://10.0.2.2:3000',
          apiKey: defaultApiKey,
          kind: ServerKind.emulator,
        ),
      ];

  /// Petunjuk singkat untuk tiap jenis.
  static String hint(ServerKind kind) => switch (kind) {
        ServerKind.railway =>
          'Samakan dengan PAYMENT_API_URL di Sparkleen Laundry (tanpa /api/transactions). API key = PAYMENT_API_KEY.',
        ServerKind.lan =>
          'Jalankan "npm start" di laptop, lalu isi IP laptop yang dicetak di terminal. HP dan laptop harus satu WiFi/hotspot.',
        ServerKind.emulator =>
          '10.0.2.2 adalah alamat komputer dari dalam emulator Android.',
        ServerKind.usb =>
          'Sambungkan kabel USB lalu jalankan: adb reverse tcp:3000 tcp:3000',
        ServerKind.device =>
          'Jalankan payment-api di HP ini (mis. lewat Termux), lalu pakai 127.0.0.1.',
        ServerKind.custom => 'Isi URL dan API key server payment-api mana pun.',
      };
}
