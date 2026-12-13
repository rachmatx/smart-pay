import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/merchant_config.dart';

/// Kesalahan API dengan pesan yang bisa langsung ditampilkan ke pengguna.
class ApiException implements Exception {
  const ApiException(
    this.message, {
    this.statusCode,
    this.kind = ApiErrorKind.server,
    this.host,
  });

  final String message;
  final int? statusCode;
  final ApiErrorKind kind;
  final String? host;

  /// Kesalahan yang kemungkinan besar diperbaiki lewat pengaturan server.
  bool get isConfigProblem => switch (kind) {
        ApiErrorKind.network ||
        ApiErrorKind.timeout ||
        ApiErrorKind.auth ||
        ApiErrorKind.wrongServer ||
        ApiErrorKind.serverConfig =>
          true,
        _ => false,
      };

  @override
  String toString() => message;
}

enum ApiErrorKind {
  /// Tidak bisa terhubung (DNS, WiFi, IP salah, server mati).
  network,
  timeout,

  /// API key kosong/salah.
  auth,

  /// URL mengarah ke sesuatu yang bukan payment-api (mis. domain Railway salah).
  wrongServer,

  /// Server hidup tapi belum dikonfigurasi lengkap (webhook secret).
  serverConfig,

  /// Data tidak ditemukan (mis. ID transaksi).
  notFound,

  /// Ditolak karena aturan bisnis (sudah dibayar, kedaluwarsa, ...).
  rejected,
  server,
}

/// Satu catatan permintaan HTTP untuk layar "Log API".
class ApiLogEntry {
  ApiLogEntry({
    required this.method,
    required this.url,
    required this.time,
    this.statusCode,
    this.durationMs,
    this.error,
    this.responseSnippet,
  });

  final String method;
  final String url;
  final DateTime time;
  final int? statusCode;
  final int? durationMs;
  final String? error;
  final String? responseSnippet;

  bool get ok => error == null && statusCode != null && statusCode! < 400;
}

/// Ring buffer log API di memori (maks. 100), aman tanpa menyimpan API key.
class ApiLog extends ChangeNotifier {
  ApiLog._();
  static final ApiLog instance = ApiLog._();

  final List<ApiLogEntry> _entries = [];
  List<ApiLogEntry> get entries => List.unmodifiable(_entries.reversed);

  void add(ApiLogEntry entry) {
    _entries.add(entry);
    if (_entries.length > 100) _entries.removeAt(0);
    notifyListeners();
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}

/// Hasil mentah permintaan: status HTTP + body JSON (bila ada).
class ApiResponse {
  const ApiResponse(this.statusCode, this.json, this.raw, this.durationMs);
  final int statusCode;
  final Map<String, dynamic>? json;
  final String raw;
  final int durationMs;
}

/// Pembungkus `http` untuk semua panggilan ke payment-api.
///
/// - Timeout dari pengaturan.
/// - Menerjemahkan semua jenis kegagalan menjadi [ApiException] berbahasa
///   Indonesia, termasuk jawaban JSON dari edge Railway (`message`, bukan
///   `error`) yang dulu tampil sebagai "Unknown error".
class ApiClient {
  ApiClient({http.Client? client, String? baseUrl, String? apiKey, Duration? timeout})
      : _client = client,
        _baseUrl = baseUrl,
        _apiKey = apiKey,
        _timeout = timeout;

  /// Klien HTTP global yang bisa diganti saat pengujian.
  static http.Client Function() clientFactory = http.Client.new;

  final http.Client? _client;
  final String? _baseUrl;
  final String? _apiKey;
  final Duration? _timeout;

  String get baseUrl => _baseUrl ?? MerchantConfig.instance.baseUrl;
  String get apiKey => _apiKey ?? MerchantConfig.instance.apiKey;
  Duration get timeout => _timeout ?? MerchantConfig.instance.timeout;

  String get host {
    final uri = Uri.tryParse(baseUrl);
    return (uri?.host.isNotEmpty ?? false) ? uri!.authority : baseUrl;
  }

  /// Kirim request dan kembalikan respons apa adanya (tanpa melempar untuk
  /// status >= 400). Melempar [ApiException] hanya untuk kegagalan jaringan.
  Future<ApiResponse> send(
    String method,
    String path, {
    Object? body,
    bool auth = true,
    Map<String, String>? query,
  }) async {
    final base = Uri.tryParse(baseUrl);
    if (base == null || base.host.isEmpty) {
      throw const ApiException(
        'URL server belum diatur atau tidak valid. Buka Saya > Server & Koneksi.',
        kind: ApiErrorKind.network,
      );
    }
    var uri = Uri.parse('$baseUrl$path');
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: {...uri.queryParameters, ...query});
    }
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      if (auth) 'X-Api-Key': apiKey,
    };
    final client = _client ?? clientFactory();
    final started = DateTime.now();
    final watch = Stopwatch()..start();
    try {
      final request = http.Request(method, uri)..headers.addAll(headers);
      if (body != null) request.body = jsonEncode(body);
      final streamed = await client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed).timeout(timeout);
      watch.stop();
      Map<String, dynamic>? json;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) json = Map<String, dynamic>.from(decoded);
      } catch (_) {}
      ApiLog.instance.add(ApiLogEntry(
        method: method,
        url: uri.toString(),
        time: started,
        statusCode: response.statusCode,
        durationMs: watch.elapsedMilliseconds,
        responseSnippet: _snippet(response.body),
      ));
      return ApiResponse(
          response.statusCode, json, response.body, watch.elapsedMilliseconds);
    } on ApiException {
      rethrow;
    } catch (e) {
      watch.stop();
      final error = _networkError(e);
      ApiLog.instance.add(ApiLogEntry(
        method: method,
        url: uri.toString(),
        time: started,
        durationMs: watch.elapsedMilliseconds,
        error: '${e.runtimeType}: $e',
      ));
      throw error;
    } finally {
      if (_client == null) client.close();
    }
  }

  /// Kirim request dan kembalikan `data` dari `{ success, data }`.
  /// Status >= 400 diubah menjadi [ApiException].
  Future<dynamic> data(
    String method,
    String path, {
    Object? body,
    String action = 'Permintaan',
    Map<String, String>? query,
  }) async {
    final response = await send(method, path, body: body, query: query);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = response.json;
      if (json == null) {
        throw ApiException(
          '$action gagal: server $host tidak menjawab JSON. Pastikan URL mengarah ke payment-api.',
          statusCode: response.statusCode,
          kind: ApiErrorKind.wrongServer,
          host: host,
        );
      }
      return json['data'];
    }
    throw describeError(response, action: action);
  }

  ApiException describeError(ApiResponse response, {String action = 'Permintaan'}) {
    final code = response.statusCode;
    final json = response.json;
    final serverMessage = json?['error']?.toString();
    final edgeMessage = json?['message']?.toString();
    final fromPaymentApi = json != null && json.containsKey('success');

    if (fromPaymentApi && serverMessage != null && serverMessage.isNotEmpty) {
      final kind = switch (code) {
        401 || 403 => ApiErrorKind.auth,
        404 => ApiErrorKind.notFound,
        409 || 410 || 400 => ApiErrorKind.rejected,
        503 => ApiErrorKind.serverConfig,
        _ => ApiErrorKind.server,
      };
      final hint = switch (kind) {
        ApiErrorKind.auth =>
          ' Samakan API key di Smart Pay dengan PAYMENT_API_KEY di server.',
        ApiErrorKind.serverConfig =>
          ' Isi PAYMENT_WEBHOOK_SECRET di server payment-api.',
        _ => '',
      };
      final clean = serverMessage.replaceAll(RegExp(r'[.\s]+$'), '');
      return ApiException('$action gagal: $clean.$hint',
          statusCode: code, kind: kind, host: host);
    }

    // Bukan jawaban payment-api: biasanya edge Railway / proxy / server lain.
    if (code == 404 && (edgeMessage?.toLowerCase().contains('application not found') ?? false)) {
      return ApiException(
        '$action gagal: aplikasi di $host tidak ditemukan (404 dari Railway). '
        'Domain salah atau layanan sudah dihapus/diganti. Perbarui URL di Server & Koneksi.',
        statusCode: code,
        kind: ApiErrorKind.wrongServer,
        host: host,
      );
    }
    if (code == 502 || code == 503 || code == 504) {
      return ApiException(
        '$action gagal: server $host tidak merespons (HTTP $code${edgeMessage != null ? ': $edgeMessage' : ''}). '
        'Layanan mungkin sedang mati, crash, atau tertidur. Cek log deploy.',
        statusCode: code,
        kind: ApiErrorKind.network,
        host: host,
      );
    }
    if (code == 404) {
      return ApiException(
        '$action gagal: endpoint tidak ada di $host (HTTP 404). URL mungkin bukan server payment-api.',
        statusCode: code,
        kind: ApiErrorKind.wrongServer,
        host: host,
      );
    }
    final detail = edgeMessage ?? serverMessage ?? _snippet(response.raw, 80);
    return ApiException(
      '$action gagal (HTTP $code dari $host)${detail != null && detail.isNotEmpty ? ': $detail' : ''}',
      statusCode: code,
      kind: code == 401 || code == 403 ? ApiErrorKind.auth : ApiErrorKind.server,
      host: host,
    );
  }

  ApiException _networkError(Object e) {
    if (e is TimeoutException) {
      return ApiException(
        'Server $host tidak menjawab dalam ${timeout.inSeconds} detik. Cek koneksi internet/WiFi atau alamat server.',
        kind: ApiErrorKind.timeout,
        host: host,
      );
    }
    if (e is HandshakeException || e is TlsException) {
      return ApiException(
        'Koneksi aman (HTTPS) ke $host gagal. Untuk server lokal gunakan http://.',
        kind: ApiErrorKind.network,
        host: host,
      );
    }
    if (e is SocketException || e is http.ClientException) {
      final text = e.toString();
      final reason = text.contains('Failed host lookup')
          ? 'nama domain tidak ditemukan'
          : text.contains('Connection refused')
              ? 'koneksi ditolak (server belum jalan atau port salah)'
              : text.contains('Network is unreachable') || text.contains('No route')
                  ? 'jaringan tidak terjangkau'
                  : 'tidak dapat terhubung';
      return ApiException(
        'Tidak bisa menghubungi $host: $reason. Periksa internet, WiFi, atau URL di Server & Koneksi.',
        kind: ApiErrorKind.network,
        host: host,
      );
    }
    return ApiException('Koneksi ke $host gagal: $e',
        kind: ApiErrorKind.network, host: host);
  }

  static String? _snippet(String body, [int max = 300]) {
    final text = body.trim();
    if (text.isEmpty) return null;
    return text.length > max ? '${text.substring(0, max)}…' : text;
  }
}

/// Ambil pesan yang layak tampil dari exception apa pun.
String friendlyError(Object error) {
  if (error is ApiException) return error.message;
  return error.toString().replaceFirst('Exception: ', '');
}
