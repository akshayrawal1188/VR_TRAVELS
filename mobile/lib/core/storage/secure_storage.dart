import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorageService {
  static const _storage = FlutterSecureStorage();
  static const _keyAccess = 'vr_access_token';
  static const _keyRefresh = 'vr_refresh_token';
  static const _keyUser = 'vr_user_json';
  static const _keyFcm = 'vr_fcm_token';
  static const _keyLang = 'vr_app_language';

  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required Map<String, dynamic> userJson,
  }) async {
    // Write sequentially to avoid WebCrypto key-generation race on first write in Flutter Web.
    await _storage.write(key: _keyAccess, value: accessToken);
    await _storage.write(key: _keyRefresh, value: refreshToken);
    await _storage.write(key: _keyUser, value: jsonEncode(userJson));
  }

  Future<void> updateTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: _keyAccess, value: accessToken);
    await _storage.write(key: _keyRefresh, value: refreshToken);
  }

  Future<void> saveUser(Map<String, dynamic> userJson) =>
      _storage.write(key: _keyUser, value: jsonEncode(userJson));

  Future<String?> _safeRead(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      // Clear corrupted entry (e.g., stale WebCrypto key mismatch) instead of crashing requests.
      try {
        await _storage.delete(key: key);
      } catch (_) {}
      return null;
    }
  }

  Future<String?> getAccessToken() => _safeRead(_keyAccess);
  Future<String?> getRefreshToken() => _safeRead(_keyRefresh);
  Future<String?> getFcmToken() => _safeRead(_keyFcm);
  Future<void> saveFcmToken(String token) =>
      _storage.write(key: _keyFcm, value: token);

  Future<String?> getLanguage() => _safeRead(_keyLang);
  Future<void> saveLanguage(String code) =>
      _storage.write(key: _keyLang, value: code);

  Future<Map<String, dynamic>?> getUser() async {
    final raw = await _safeRead(_keyUser);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearSession() async {
    await _storage.delete(key: _keyAccess);
    await _storage.delete(key: _keyRefresh);
    await _storage.delete(key: _keyUser);
  }
}
