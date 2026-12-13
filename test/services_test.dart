import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_pay/config/server_profile.dart';
import 'package:smart_pay/services/api_client.dart';
import 'package:smart_pay/services/app_settings.dart';
import 'package:smart_pay/services/connection_tester.dart';
import 'package:smart_pay/services/payment_service.dart';
import 'package:smart_pay/services/qr_parser.dart';

ApiClient clientWith(MockClientHandler handler, {String base = 'https://pay.example.app'}) =>
    ApiClient(
      client: MockClient(handler),
      baseUrl: base,
      apiKey: 'k',
      timeout: const Duration(seconds: 2),
    );

http.Response json(int code, Object body) => http.Response(jsonEncode(body), code,
    headers: {'content-type': 'application/json'});

void main() {
  group('normalizeBaseUrl', () {
    test('membuang /api/transactions dan garis miring', () {
      expect(normalizeBaseUrl('https://x.up.railway.app/api/transactions/'),
          'https://x.up.railway.app');
    });
    test('menambah skema yang sesuai', () {
      expect(normalizeBaseUrl('192.168.1.5:3000'), 'http://192.168.1.5:3000');
      expect(normalizeBaseUrl('x.up.railway.app'), 'https://x.up.railway.app');
      expect(normalizeBaseUrl('localhost:3000'), 'http://localhost:3000');
    });
    test('validasi', () {
      expect(validateBaseUrl(''), isNotNull);
      expect(validateBaseUrl('ftp://a'), isNotNull);
      expect(validateBaseUrl('http://10.0.2.2:3000'), isNull);
    });
  });

  group('QrParser', () {
    test('link pembayaran dan ID polos', () {
      final a = QrParser.parse('smartpay://pay?id=abc-1&from=sparkleen') as PaymentScan;
      expect(a.transactionId, 'abc-1');
      expect(a.source, 'sparkleen');
      expect((QrParser.parse('3f2a9c1e-1b2c-4d5e-8f90-0a1b2c3d4e5f') as PaymentScan).transactionId,
          '3f2a9c1e-1b2c-4d5e-8f90-0a1b2c3d4e5f');
      expect((QrParser.parse('Pembayaran Nota: LAU/2026/0001') as PaymentScan).transactionId,
          'LAU/2026/0001');
      expect((QrParser.parse('https://web.example/bayar?transaction_id=T-9') as PaymentScan).transactionId,
          'T-9');
    });
    test('link konfigurasi', () {
      final c = QrParser.parse(
              'smartpay://config?name=Laptop&url=http%3A%2F%2F192.168.1.7%3A3000%2Fapi%2Ftransactions&key=a%26b')
          as ConfigScan;
      expect(c.name, 'Laptop');
      expect(c.baseUrl, 'http://192.168.1.7:3000');
      expect(c.apiKey, 'a&b');
      expect(QrParser.parse('smartpay://config?url=ftp://x'), isA<UnknownScan>());
    });
    test('teks acak ditolak', () {
      expect(QrParser.parse('halo dunia apa kabar'), isA<UnknownScan>());
      expect(QrParser.parse(''), isA<UnknownScan>());
    });
  });

  group('ApiClient error', () {
    test('404 dari edge Railway tidak lagi "Unknown error"', () async {
      final api = clientWith((_) async => json(404, {
            'status': 'error',
            'code': 404,
            'message': 'Application not found',
            'request_id': 'x',
          }));
      final service = PaymentService(client: api);
      await expectLater(
        service.checkStatus(transactionId: 'abc'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.wrongServer)
            .having((e) => e.message, 'message', contains('tidak ditemukan (404 dari Railway)'))),
      );
    });
    test('pesan payment-api diteruskan dengan petunjuk', () async {
      final api = clientWith((_) async => json(403, {'success': false, 'error': 'API key tidak valid'}));
      await expectLater(
        PaymentService(client: api).checkStatus(transactionId: 'abc'),
        throwsA(isA<ApiException>()
            .having((e) => e.kind, 'kind', ApiErrorKind.auth)
            .having((e) => e.message, 'message', contains('PAYMENT_API_KEY'))),
      );
    });
    test('502 dan HTML dijelaskan', () async {
      final api = clientWith((_) async => http.Response('<html>bad gateway</html>', 502));
      await expectLater(PaymentService(client: api).checkStatus(transactionId: 'a'),
          throwsA(isA<ApiException>().having((e) => e.message, 'm', contains('HTTP 502'))));
    });
    test('gagal jaringan', () async {
      final api = clientWith((_) async => throw const SocketException('Connection refused'));
      await expectLater(PaymentService(client: api).checkStatus(transactionId: 'a'),
          throwsA(isA<ApiException>().having((e) => e.kind, 'k', ApiErrorKind.network)));
    });
    test('sukses mengurai data dan mengirim API key', () async {
      late http.BaseRequest seen;
      final api = clientWith((req) async {
        seen = req;
        return json(200, {
          'success': true,
          'data': {'id': 'abc', 'amount': 25000, 'method': 'QRIS', 'status': 'PENDING'},
        });
      });
      final trx = await PaymentService(client: api).checkStatus(transactionId: 'abc');
      expect(trx.amount, 25000);
      expect(seen.headers['X-Api-Key'], 'k');
      expect(seen.url.path, '/api/transactions/abc/status');
    });
  });

  group('ConnectionTester', () {
    const profile = ServerProfile(id: 't', name: 'T', baseUrl: 'https://pay.example.app', apiKey: 'k');

    test('semua langkah hijau', () async {
      final tester = ConnectionTester(clientFor: (_) => clientWith((req) async {
            if (req.url.path == '/health') return json(200, {'status': 'OK', 'mode': 'SIMULATION', 'version': '1.1.0'});
            return json(200, {
              'success': true,
              'data': {'merchant': {'id': 'M1', 'name': 'Sparkleen'}, 'callback_signing': true, 'callback_url_set': true},
            });
          }));
      final report = await tester.run(profile);
      expect(report.ready, isTrue);
      expect(report.merchantName, 'Sparkleen');
    });

    test('server tanpa webhook secret ditandai gagal', () async {
      final tester = ConnectionTester(clientFor: (_) => clientWith((req) async {
            if (req.url.path == '/health') return json(200, {'status': 'OK'});
            return json(200, {'success': true, 'data': {'merchant': {'name': 'S'}, 'callback_signing': false}});
          }));
      final report = await tester.run(profile);
      expect(report.ready, isFalse);
      expect(report.summary, contains('PAYMENT_WEBHOOK_SECRET'));
    });

    test('domain Railway salah berhenti di langkah server', () async {
      final tester = ConnectionTester(clientFor: (_) => clientWith(
          (_) async => json(404, {'status': 'error', 'code': 404, 'message': 'Application not found'})));
      final report = await tester.run(profile);
      expect(report.ready, isFalse);
      expect(report.summary, contains('Railway'));
    });

    test('server lama tanpa /api/ping', () async {
      final tester = ConnectionTester(clientFor: (_) => clientWith((req) async {
            if (req.url.path == '/health') return json(200, {'status': 'OK'});
            if (req.url.path == '/api/ping') return http.Response('Cannot GET /api/ping', 404);
            return json(200, {'success': true, 'data': []});
          }));
      final report = await tester.run(profile);
      expect(report.ready, isTrue);
    });
  });

  group('AppSettings', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppSettings.instance.debugReset();
    });

    test('profil tersimpan dan bisa dimuat ulang', () async {
      final s = AppSettings.instance;
      await s.load();
      await s.upsertProfile(
        const ServerProfile(id: 'x', name: 'Laptop', baseUrl: '192.168.1.9:3000/', apiKey: ' k2 '),
        activate: true,
      );
      expect(s.active.baseUrl, 'http://192.168.1.9:3000');
      expect(s.active.apiKey, 'k2');
      s.debugReset();
      await s.load();
      expect(s.active.id, 'x');
      expect(s.profiles.length, ServerPresets.defaults().length + 1);
    });

    test('profil bawaan bisa diubah', () async {
      final s = AppSettings.instance;
      await s.load();
      final lan = s.profiles.firstWhere((p) => p.id == 'lan');
      await s.upsertProfile(lan.copyWith(baseUrl: 'http://192.168.1.7:3000'), activate: true);
      expect(s.active.baseUrl, 'http://192.168.1.7:3000');
      expect(s.profiles.length, ServerPresets.defaults().length);
    });

    test('PIN bawaan dan ubah PIN', () async {
      final s = AppSettings.instance;
      await s.load();
      expect(s.verifyPin('123456'), isTrue);
      await s.changePin('482915');
      expect(s.verifyPin('123456'), isFalse);
      expect(s.verifyPin('482915'), isTrue);
      await s.resetPin();
      expect(s.verifyPin('123456'), isTrue);
    });
  });
}
