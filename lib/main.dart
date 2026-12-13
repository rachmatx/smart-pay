import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';

import 'config/app_theme.dart';
import 'screens/deep_link_payment_screen.dart';
import 'screens/main_screen.dart';
import 'services/deep_link.dart';

/// Titik masuk utama aplikasi SmartPay.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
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

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartPay',
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const MainScreen(),
    );
  }
}
