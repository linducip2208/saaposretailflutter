import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tenant_service.dart';

/// Token otentikasi WAJIB di secure storage (Keystore/Keychain),
/// bukan SharedPreferences plaintext. Di-scope per tenant agar satu
/// perangkat bisa dipakai banyak toko tanpa sesi tercampur.
class SecureTokenStorage {
  static const _legacyKey = 'auth_token';

  static final SecureTokenStorage _instance = SecureTokenStorage._();
  factory SecureTokenStorage() => _instance;
  SecureTokenStorage._();

  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  String get _scopedKey => 'auth_token_${TenantService().scopeKey}';

  Future<String?> readToken() async {
    var token = await _secure.read(key: _scopedKey);
    if (token != null && token.isNotEmpty) return token;
    // Fallback: token era pra-multi-tenant (kunci global). Dibaca apa
    // adanya agar kasir lama tidak langsung logout setelah update.
    token = await _secure.read(key: _legacyKey);
    if (token != null && token.isNotEmpty) return token;
    // Migrasi sekali jalan dari penyimpanan lama (plaintext prefs).
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(_legacyKey);
    if (legacy != null && legacy.isNotEmpty) {
      await _secure.write(key: _scopedKey, value: legacy);
      await prefs.remove(_legacyKey);
      return legacy;
    }
    return null;
  }

  Future<void> writeToken(String token) =>
      _secure.write(key: _scopedKey, value: token);

  /// Hapus token tenant aktif + sisa legacy (agar tidak bocor lintas toko).
  Future<void> clearToken() async {
    await _secure.delete(key: _scopedKey);
    await _secure.delete(key: _legacyKey);
  }
}
