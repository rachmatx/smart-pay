import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_pay/main.dart';
import 'package:smart_pay/screens/history_screen.dart';
import 'package:smart_pay/screens/profile_screen.dart';
import 'package:smart_pay/screens/settings/server_form_screen.dart';
import 'package:smart_pay/screens/settings/server_settings_screen.dart';
import 'package:smart_pay/screens/test_bill_screen.dart';
import 'package:smart_pay/screens/wallet_screen.dart';
import 'package:smart_pay/services/api_client.dart';
import 'package:smart_pay/services/app_settings.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AppSettings.instance.debugReset();
    await AppSettings.instance.load();
    // Semua request ke "server" gagal cepat agar tes tidak menyentuh jaringan.
    ApiClient.clientFactory = () => MockClient((_) async => http.Response('{}', 404));
  });

  testWidgets('beranda tampil dengan indikator server', (tester) async {
    await tester.pumpWidget(const SmartPayApp());
    await tester.pumpAndSettle();
    expect(find.text('Smart Pay'), findsOneWidget);
    expect(find.text('Railway (online)'), findsOneWidget);
    expect(find.text('Tagihan Uji'), findsOneWidget);
  });

  testWidgets('tab Saya membuka Server & Koneksi', (tester) async {
    await tester.pumpWidget(const SmartPayApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saya'));
    await tester.pumpAndSettle();
    expect(find.text('Server & Koneksi'), findsOneWidget);
    await tester.tap(find.text('Server & Koneksi'));
    await tester.pumpAndSettle();
    expect(find.byType(ServerSettingsScreen), findsOneWidget);
    expect(find.text('Laptop via WiFi'), findsOneWidget);
    expect(find.text('Tes Koneksi'), findsOneWidget);
  });

  // Ukuran HP kecil (360x740) untuk menangkap overflow tata letak.
  for (final entry in <String, Widget Function()>{
    'Saya': () => const ProfileScreen(),
    'Server & Koneksi': () => const ServerSettingsScreen(),
    'Tambah server': () => const ServerFormScreen(),
    'Tagihan uji': () => const TestBillScreen(),
    'Dompet': () => const WalletScreen(),
    'Riwayat': () => const HistoryScreen(),
  }.entries) {
    testWidgets('layar ${entry.key} tampil tanpa overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: entry.value()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
