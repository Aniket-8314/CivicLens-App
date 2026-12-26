import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/storage/secure_token_storage.dart';
import '../models/user_model.dart';

/// Connects directly to your shared FastAPI `/users/*` endpoints.
class AuthRepository {
  final Dio _dio;
  final SecureTokenStorage _storage;

  AuthRepository(this._dio, this._storage);

  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    final res = await _dio.post('/users/login', data: {
      'email': email.trim(),
      'password': password,
    });
    final token = (res.data as Map<String, dynamic>)['access_token'] as String;
    await _storage.saveToken(token);
    return fetchMeAndCache();
  }

  Future<UserModel> register({
    required String fullName,
    required String email,
    required String password,
    String? authoritySecret,
    String? role,
  }) async {
    final hasSecret = authoritySecret != null && authoritySecret.trim().isNotEmpty;
    await _dio.post('/users/register', data: {
      'full_name': fullName.trim(),
      'email': email.trim(),
      'password': password,
      'authority_secret': hasSecret ? authoritySecret.trim() : null,
      'role': hasSecret ? (role ?? 'authority') : null,
    });
    return login(email: email, password: password);
  }

  Future<UserModel> fetchMeAndCache() async {
    final res = await _dio.get('/users/me');
    final map = res.data as Map<String, dynamic>;
    final userJson = (map['user'] as Map<String, dynamic>?) ?? map;
    final user = UserModel.fromJson(userJson);
    await _storage.saveCachedUserJson(jsonEncode(user.toJson()));
    return user;
  }

  Future<UserModel?> loadCachedUser() async {
    final token = await _storage.readToken();
    final raw = await _storage.readCachedUserJson();
    if (token == null || raw == null) return null;
    try {
      return UserModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<UserModel> updatePreferences({String? telegramChatId}) async {
    final res = await _dio.patch('/users/me/preferences', data: {
      'telegram_chat_id':
          (telegramChatId != null && telegramChatId.trim().isNotEmpty)
              ? telegramChatId.trim()
              : null,
    });
    final user = UserModel.fromJson(res.data as Map<String, dynamic>);
    await _storage.saveCachedUserJson(jsonEncode(user.toJson()));
    return user;
  }

  Future<List<UserModel>> listFieldWorkers() async {
    final res = await _dio.get('/users/field-workers');
    final list = (res.data as List?) ?? [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(UserModel.fromJson)
        .toList();
  }

  Future<void> logout() => _storage.clearSession();
}
