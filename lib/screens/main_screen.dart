import 'package:flutter/material.dart';

import '../config/app_theme.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'qr_scanner_screen.dart';
import 'wallet_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  int _reload = 0;

  /// Tab dibangun ulang saat dibuka agar data (riwayat, saldo) selalu baru.
  Widget _screenFor(int index) => switch (index) {
        1 => const HistoryScreen(),
        3 => const WalletScreen(),
        4 => const ProfileScreen(),
        _ => HomeScreen(onOpenTab: (i) => setState(() => _currentIndex = i)),
      };

  Future<void> _openQrScanner() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (mounted) setState(() => _reload++); // muat ulang tab aktif
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: KeyedSubtree(
        key: ValueKey('$_currentIndex-$_reload'),
        child: _screenFor(_currentIndex),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openQrScanner,
        backgroundColor: AppTheme.primaryColor,
        shape: const CircleBorder(),
        elevation: 4,
        tooltip: 'Scan QR / Bayar',
        child: const Icon(
          Icons.qr_code_scanner,
          color: Colors.white,
          size: 28,
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        color: AppTheme.surface,
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(0, Icons.home_filled, Icons.home_outlined, 'Beranda'),
            _buildNavItem(1, Icons.history, Icons.history, 'Riwayat'),
            const SizedBox(width: 48), // Space for FAB
            _buildNavItem(3, Icons.account_balance_wallet, Icons.account_balance_wallet_outlined, 'Dompet'),
            _buildNavItem(4, Icons.person, Icons.person_outline, 'Saya'),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData activeIcon, IconData inactiveIcon, String label) {
    final isSelected = _currentIndex == index;
    final color = isSelected ? AppTheme.primaryColor : AppTheme.textSecondary.withValues(alpha: 0.6);

    return InkWell(
      onTap: () {
        setState(() {
          _currentIndex = index;
        });
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isSelected ? activeIcon : inactiveIcon,
            color: color,
            size: 24,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
