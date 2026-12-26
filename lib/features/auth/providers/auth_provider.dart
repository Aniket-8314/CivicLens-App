import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../data/auth_repository.dart';
import '../models/user_model.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    ref.watch(dioProvider),
    ref.watch(tokenStorageProvider),
  );
});

class AuthState {
  final UserModel? user;
  final bool isInitializing;
  final bool sessionExpired;

  const AuthState({
    this.user,
    this.isInitializing = true,
    this.sessionExpired = false,
  });

  bool get isLoggedIn => user != null;
  bool get isAdmin => user?.isAdmin ?? false;
  bool get isAuthority => user?.isAuthorityOrAdmin ?? false;
  bool get isFieldWorker => user?.isFieldWorker ?? false;
  bool get isStaff => user?.isStaff ?? false;

  AuthState copyWith({
    UserModel? user,
    bool clearUser = false,
    bool? isInitializing,
    bool? sessionExpired,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isInitializing: isInitializing ?? this.isInitializing,
      sessionExpired: sessionExpired ?? this.sessionExpired,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final AuthRepository _repo;

  AuthNotifier(this._repo) : super(const AuthState()) {
    _restoreSession();
  }

  /// Restores the cached session immediately on launch (great offline UX &
  /// seamless after app updates), then refreshes `/users/me` in the background.
  Future<void> _restoreSession() async {
    final cached = await _repo.loadCachedUser();
    if (cached != null) {
      state = AuthState(user: cached, isInitializing: false);
      try {
        final fresh = await _repo.fetchMeAndCache();
        state = AuthState(user: fresh, isInitializing: false);
      } catch (_) {
        // Keep cached user if offline; 401 listener handles expired JWT.
      }
    } else {
      state = const AuthState(isInitializing: false);
    }
  }

  Future<void> login(String email, String password) async {
    final user = await _repo.login(email: email, password: password);
    state = AuthState(user: user, isInitializing: false, sessionExpired: false);
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String password,
    String? authoritySecret,
    String? role,
  }) async {
    final user = await _repo.register(
      fullName: fullName,
      email: email,
      password: password,
      authoritySecret: authoritySecret,
      role: role,
    );
    state = AuthState(user: user, isInitializing: false, sessionExpired: false);
  }

  Future<void> updatePreferences({String? telegramChatId}) async {
    final updated = await _repo.updatePreferences(telegramChatId: telegramChatId);
    state = state.copyWith(user: updated);
  }

  Future<void> handleSessionExpired() async {
    if (!state.isLoggedIn) return;
    await _repo.logout();
    state = const AuthState(isInitializing: false, sessionExpired: true);
  }

  void clearSessionExpiredBanner() {
    state = state.copyWith(sessionExpired: false);
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const AuthState(isInitializing: false);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final notifier = AuthNotifier(ref.watch(authRepositoryProvider));
  ref.listen<int>(sessionExpiryProvider, (_, __) {
    notifier.handleSessionExpired();
  });
  return notifier;
});
