import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/secure_token_storage.dart';

/// Shared provider for encrypted JWT storage.
final tokenStorageProvider = Provider<SecureTokenStorage>((ref) {
  return SecureTokenStorage();
});

/// Callback fired when the backend returns HTTP 401 (e.g., JWT expired after 60m).
/// The auth notifier registers itself so the UI can smoothly prompt re-login
/// without losing any offline drafts or user settings.
class SessionExpiryNotifier extends StateNotifier<int> {
  SessionExpiryNotifier() : super(0);
  void notifyExpired() => state = state + 1;
}

final sessionExpiryProvider =
    StateNotifierProvider<SessionExpiryNotifier, int>((ref) {
  return SessionExpiryNotifier();
});

/// Dio HTTP client (Flutter's equivalent of Axios in `frontend/src/services/api.js`).
final dioProvider = Provider<Dio>((ref) {
  final tokenStorage = ref.watch(tokenStorageProvider);

  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 25),
      sendTimeout: const Duration(seconds: 30),
      headers: {
        'Accept': 'application/json',
        if (AppConfig.apiKey.isNotEmpty) 'X-API-Key': AppConfig.apiKey,
      },
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        if (AppConfig.apiBaseUrl.trim().isEmpty) {
          return handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.unknown,
              message: 'Service is not configured in this build.',
            ),
          );
        }
        final token = await tokenStorage.readToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        return handler.next(options);
      },
      onError: (error, handler) {
        if (error.response?.statusCode == 401) {
          ref.read(sessionExpiryProvider.notifier).notifyExpired();
        }
        return handler.next(error);
      },
    ),
  );

  return dio;
});

/// Extracts a readable, public-safe error message from API responses.
/// Never leaks raw SQL errors, stack traces, or internal details on HTTP 5xx.
String parseApiError(Object error, {String fallback = 'Something went wrong.'}) {
  if (error is DioException) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.connectionError) {
      return 'No internet or server unreachable.';
    }

    final statusCode = error.response?.statusCode ?? 0;
    if (statusCode >= 500) {
      return 'Server is temporarily unavailable. Please try again in a moment.';
    }
    if (statusCode == 429) {
      final retryAfter = error.response?.headers.value('retry-after');
      return retryAfter != null && retryAfter.isNotEmpty
          ? 'Too many requests. Please wait ${retryAfter}s and try again.'
          : 'Too many requests. Please wait a moment and try again.';
    }
    if (statusCode == 403) {
      return 'Access denied. Please check your permissions and try again.';
    }
    if (statusCode == 401) {
      return 'Authentication required. Please sign in and try again.';
    }

    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final detail = data['detail'];
      if (detail is String && detail.isNotEmpty) {
        // Extra safety net: never show raw SQL or Python tracebacks to users.
        final lower = detail.toLowerCase();
        if (lower.contains('select ') ||
            lower.contains('operationalerror') ||
            lower.contains('traceback')) {
          return 'Server is temporarily unavailable. Please try again in a moment.';
        }
        return detail;
      }
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] is String) {
          return first['msg'] as String;
        }
      }
    }

    if (error.type == DioExceptionType.unknown &&
        error.message != null &&
        error.message!.isNotEmpty) {
      return error.message!;
    }
  }
  if (error is Exception) {
    final msg = error.toString().replaceFirst('Exception: ', '').trim();
    if (msg.isNotEmpty) return msg;
  }
  return fallback;
}
