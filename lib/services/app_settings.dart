import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/server_profile.dart';

/// Pengaturan aplikasi yang disimpan di perangkat (SharedPreferences).
///
/// Singleton agar service lama (`PaymentService()`) tetap bisa membaca
/// server aktif tanpa harus diteruskan lewat konstruktor.
class AppSettings extends ChangeNotifier {
  AppSettings._();

  static final AppSettings instance = AppSettings._();

  static const defaultPin = '123456';
  static const defaultTimeoutSeconds = 20;
  static const _kProfiles = 'server_profiles_v1';
  static const _kActive = 'server_active_id';
  static const _kTimeout = 'http_timeout_seconds';
  static const _kBiometric = 'biometric_enabled';
  static const _kPinHash = 'pin_hash';
  static const _kPinSalt = 'pin_salt';
  static const _kTopUp = 'wallet_topup_total';
  static const _kStartBalance = 'wallet_start_balance';

  SharedPreferences? _prefs;

  List<ServerProfile> _profiles = List.of(ServerPresets.defaults());
  String _activeId = 'railway';
  int _timeoutSeconds = defaultTimeoutSeconds;
  bool _biometricEnabled = true;
  String? _pinHash;
  String? _pinSalt;
  double _topUpTotal = 0;
  double _startBalance = 1250000;

  List<ServerProfile> get profiles => List.unmodifiable(_profiles);
  String get activeId => _activeId;
  int get timeoutSeconds => _timeoutSeconds;
  Duration get timeout => Duration(seconds: _timeoutSeconds);
  bool get biometricEnabled => _biometricEnabled;
  bool get usesDefaultPin => _pinHash == null;
  double get topUpTotal => _topUpTotal;
  double get startBalance => _startBalance;

  ServerProfile get active => _profiles.firstWhere(
        (p) => p.id == _activeId,
        orElse: () => _profiles.isNotEmpty
            ? _profiles.first
            : ServerPresets.defaults().first,
      );

  /// Muat dari penyimpanan. Aman dipanggil berkali-kali.
  Future<void> load() async {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    final rawProfiles = prefs.getString(_kProfiles);
    if (rawProfiles != null) {
      final decoded = ServerProfile.decodeList(rawProfiles);
      if (decoded.isNotEmpty) _profiles = decoded;
    }
    _activeId = prefs.getString(_kActive) ?? _activeId;
    _timeoutSeconds = prefs.getInt(_kTimeout) ?? _timeoutSeconds;
    _biometricEnabled = prefs.getBool(_kBiometric) ?? _biometricEnabled;
    _pinHash = prefs.getString(_kPinHash);
    _pinSalt = prefs.getString(_kPinSalt);
    _topUpTotal = prefs.getDouble(_kTopUp) ?? _topUpTotal;
    _startBalance = prefs.getDouble(_kStartBalance) ?? _startBalance;
    notifyListeners();
  }

  Future<void> _saveProfiles() async {
    await _prefs?.setString(_kProfiles, ServerProfile.encodeList(_profiles));
    await _prefs?.setString(_kActive, _activeId);
  }

  Future<void> setActive(String id) async {
    if (!_profiles.any((p) => p.id == id)) return;
    _activeId = id;
    notifyListeners();
    await _saveProfiles();
  }

  /// Tambah profil baru atau perbarui yang id-nya sama.
  Future<ServerProfile> upsertProfile(ServerProfile profile,
      {bool activate = false}) async {
    final normalized = profile.copyWith(
      baseUrl: normalizeBaseUrl(profile.baseUrl),
      apiKey: profile.apiKey.trim(),
      name: profile.name.trim().isEmpty ? 'Server' : profile.name.trim(),
    );
    final index = _profiles.indexWhere((p) => p.id == normalized.id);
    _profiles = index >= 0
        ? [for (final p in _profiles) p.id == normalized.id ? normalized : p]
        : [..._profiles, normalized];
    if (activate) _activeId = normalized.id;
    notifyListeners();
    await _saveProfiles();
    return normalized;
  }

  Future<void> deleteProfile(String id) async {
    if (_profiles.length <= 1) return;
    _profiles = _profiles.where((p) => p.id != id).toList();
    if (_activeId == id) _activeId = _profiles.first.id;
    notifyListeners();
    await _saveProfiles();
  }

  /// Kembalikan daftar server ke bawaan pabrik.
  Future<void> resetProfiles() async {
    _profiles = List.of(ServerPresets.defaults());
    _activeId = _profiles.first.id;
    notifyListeners();
    await _saveProfiles();
  }

  static String newProfileId() =>
      'p${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  Future<void> setTimeoutSeconds(int seconds) async {
    _timeoutSeconds = seconds.clamp(5, 120);
    notifyListeners();
    await _prefs?.setInt(_kTimeout, _timeoutSeconds);
  }

  Future<void> setBiometricEnabled(bool value) async {
    _biometricEnabled = value;
    notifyListeners();
    await _prefs?.setBool(_kBiometric, value);
  }

  // ---------------------------------------------------------------- PIN ---

  String _hash(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  bool verifyPin(String pin) {
    final hash = _pinHash;
    final salt = _pinSalt;
    if (hash == null || salt == null) return pin == defaultPin;
    return _hash(pin, salt) == hash;
  }

  Future<void> changePin(String newPin) async {
    final random = Random.secure();
    final salt = base64Url.encode(List.generate(16, (_) => random.nextInt(256)));
    _pinSalt = salt;
    _pinHash = _hash(newPin, salt);
    notifyListeners();
    await _prefs?.setString(_kPinSalt, salt);
    await _prefs?.setString(_kPinHash, _pinHash!);
  }

  Future<void> resetPin() async {
    _pinHash = null;
    _pinSalt = null;
    notifyListeners();
    await _prefs?.remove(_kPinHash);
    await _prefs?.remove(_kPinSalt);
  }

  // ------------------------------------------------------------- Dompet ---

  Future<void> addTopUp(double amount) async {
    _topUpTotal += amount;
    notifyListeners();
    await _prefs?.setDouble(_kTopUp, _topUpTotal);
  }

  Future<void> resetWallet() async {
    _topUpTotal = 0;
    _startBalance = 1250000;
    notifyListeners();
    await _prefs?.remove(_kTopUp);
    await _prefs?.remove(_kStartBalance);
  }

  /// Hanya untuk pengujian.
  @visibleForTesting
  void debugReset() {
    _prefs = null;
    _profiles = List.of(ServerPresets.defaults());
    _activeId = 'railway';
    _timeoutSeconds = defaultTimeoutSeconds;
    _biometricEnabled = true;
    _pinHash = null;
    _pinSalt = null;
    _topUpTotal = 0;
    _startBalance = 1250000;
  }
}
