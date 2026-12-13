import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:smart_pay/main.dart';
import 'package:smart_pay/models/transaction.dart';
import 'package:smart_pay/screens/deep_link_payment_screen.dart';
import 'package:smart_pay/services/deep_link.dart';

void main() {
  group('PaymentLink.parse', () {
    test('menerima link pembayaran Sparkleen', () {
      final link = PaymentLink.parse(Uri.parse(
        'smartpay://pay?id=3f2a9c1e-1b2c-4d5e-8f90-0a1b2c3d4e5f&from=sparkleen',
      ));
      expect(link, isNotNull);
      expect(link!.transactionId, '3f2a9c1e-1b2c-4d5e-8f90-0a1b2c3d4e5f');
      expect(link.sourceLabel, 'Sparkleen');
    });

    test('menerima link tanpa asal', () {
      final link = PaymentLink.parse(Uri.parse('smartpay://pay?id=abc-123'));
      expect(link?.transactionId, 'abc-123');
      expect(link?.sourceLabel, isNull);
    });

    test('menolak scheme, host, atau ID yang tidak valid', () {
      for (final raw in [
        'https://pay?id=abc',
        'smartpay://other?id=abc',
        'smartpay://pay',
        'smartpay://pay?id=',
        'smartpay://pay?id=a%20b',
        'smartpay://pay?id=${'x' * 200}',
      ]) {
        expect(PaymentLink.parse(Uri.parse(raw)), isNull, reason: raw);
      }
    });

    test('asal yang tidak dikenal tidak memunculkan tombol kembali', () {
      final link = PaymentLink.parse(Uri.parse('smartpay://pay?id=a&from=evil'));
      expect(link?.sourceLabel, isNull);
    });
  });

  group('DeepLinkPaymentScreen', () {
    testWidgets('tagihan PENDING diteruskan ke konfirmasi', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: DeepLinkPaymentScreen(
          transactionId: 'trx-1',
          loadTransaction: (id) async => TransactionModel(
            transactionId: id,
            amount: 25000,
            method: 'QRIS',
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi Pembayaran'), findsOneWidget);
    });

    testWidgets('tagihan lunas menampilkan pesan dan tombol coba lagi',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: DeepLinkPaymentScreen(
          transactionId: 'trx-2',
          loadTransaction: (id) async => TransactionModel(
            transactionId: id,
            amount: 25000,
            method: 'QRIS',
            status: 'SUCCESS',
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Tagihan ini sudah lunas.'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
    });
  });

  testWidgets('link masuk membuka layar tagihan dan mencatat asal',
      (tester) async {
    addTearDown(DeepLinkSession.clear);
    await tester.pumpWidget(SmartPayApp(
      links: Stream.value(Uri.parse('smartpay://pay?id=trx-9&from=sparkleen')),
    ));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Memuat Tagihan'), findsOneWidget);
    expect(DeepLinkSession.returnLabel, 'Sparkleen');
  });
}
