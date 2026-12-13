import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import 'config/app_theme.dart';
import 'screens/deep_link_payment_screen.dart';
import 'screens/main_screen.dart';
import 'screens/settings/import_config.dart';
import 'services/app_settings.dart';
import 'services/deep_link.dart';
import 'services/qr_parser.dart';

/// Titik masuk utama aplikasi SmartPay.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  runApp(SmartPayApp(links: AppLinks().uriLinkStream));
}

class SmartPayApp extends StatefulWidget {
  const SmartPayApp({super.key, this.links});

  /// Aliran link masuk (`smartpay://pay?id=...`), termasuk link awal saat
  /// aplikasi dibuka dari keadaan tertutup.
  final Stream<Uri>? links;

  @override
  State<SmartPayApp> createState() => _SmartPayAppState();
}

class _SmartPayAppState extends State<SmartPayApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<Uri>? _linkSub;

  @override
  void initState() {
    super.initState();
    _linkSub = widget.links?.listen(_openLink, onError: (_) {});
  }

  void _openLink(Uri uri) {
    if (uri.scheme.toLowerCase() == PaymentLink.scheme &&
        uri.host.toLowerCase() == 'config') {
      _openConfigLink(uri);
      return;
    }
    final link = PaymentLink.parse(uri);
    if (link == null) return;
    DeepLinkSession.returnLabel = link.sourceLabel;
    // Tunggu navigator siap (link awal bisa tiba sebelum frame pertama).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _navigatorKey.currentState;
      if (navigator == null) return;
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) =>
              DeepLinkPaymentScreen(transactionId: link.transactionId),
        ),
        (route) => route.isFirst,
      );
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// `smartpay://config?...` dari QR/link: selalu minta konfirmasi dulu.
  void _openConfigLink(Uri uri) {
    final config = QrParser.parseConfig(uri);
    if (config == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Context overlay berada di bawah Navigator, jadi bisa membuka dialog.
      final context = _navigatorKey.currentState?.overlay?.context;
      if (context == null) return;
      confirmImportConfig(context, config);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Pay',
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const MainScreen(),
    );
  }
}
