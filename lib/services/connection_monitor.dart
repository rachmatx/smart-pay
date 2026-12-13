import 'package:flutter/foundation.dart';

import 'app_settings.dart';
import 'connection_tester.dart';

/// Menyimpan hasil tes koneksi terakhir untuk server aktif, dipakai
/// indikator status di beranda dan halaman Saya.
class ConnectionMonitor extends ChangeNotifier {
  ConnectionMonitor._() {
    AppSettings.instance.addListener(_onSettingsChanged);
  }

  static final ConnectionMonitor instance = ConnectionMonitor._();

  ConnectionReport? _report;
  bool _checking = false;
  String? _profileKey;

  ConnectionReport? get report => _report;
  bool get checking => _checking;

  String _keyOf() {
    final p = AppSettings.instance.active;
    return '${p.id}|${p.baseUrl}|${p.apiKey}';
  }

  void _onSettingsChanged() {
    if (_profileKey != null && _profileKey != _keyOf()) {
      _report = null;
      _profileKey = null;
      notifyListeners();
    }
  }

  /// Simpan hasil tes yang dijalankan dari layar lain.
  void record(ConnectionReport report) {
    final active = AppSettings.instance.active;
    if (report.profile.id != active.id) return;
    _report = report;
    _profileKey = _keyOf();
    notifyListeners();
  }

  Future<ConnectionReport> refresh() async {
    _checking = true;
    notifyListeners();
    try {
      final report = await ConnectionTester().run(AppSettings.instance.active);
      _report = report;
      _profileKey = _keyOf();
      return report;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }
}
