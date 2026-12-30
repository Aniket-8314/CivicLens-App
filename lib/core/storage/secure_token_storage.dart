import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores sensitive data (like JWT access tokens) encrypted using the Android
/// Keystore / EncryptedSharedPreferences, with an in-memory cache so HTTP
/// requests don't hit Keystore disk storage on every single API call.
///
/// Update Safety:
/// Because Android ties Keystore entries to the app's `applicationId` and
/// signing certificate, tokens survive in-place app updates seamlessly.
class SecureTokenStorage {
  SecureTokenStorage()
      : _storage = const FlutterSecureStorage(
          aOptions: AndroidOptions(encryptedSharedPreferences: true),
        );

  final FlutterSecureStorage _storage;

  static const _keyAccessToken = 'civiclens_jwt_access_token';
  static const _keyCachedUserJson = 'civiclens_cached_user_json';

  String? _cachedToken;
  bool _tokenLoaded = false;

  Future<String?> readToken() async {
    if (_tokenLoaded) return _cachedToken;
    _cachedToken = await _storage.read(key: _keyAccessToken);
    _tokenLoaded = true;
    return _cachedToken;
  }

  Future<void> saveToken(String token) async {
    _cachedToken = token;
    _tokenLoaded = true;
    await _storage.write(key: _keyAccessToken, value: token);
  }

  Future<String?> readCachedUserJson() =>
      _storage.read(key: _keyCachedUserJson);

  Future<void> saveCachedUserJson(String userJson) =>
      _storage.write(key: _keyCachedUserJson, value: userJson);

  Future<void> clearSession() async {
    _cachedToken = null;
    _tokenLoaded = true;
    await _storage.delete(key: _keyAccessToken);
    await _storage.delete(key: _keyCachedUserJson);
  }
}
