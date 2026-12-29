import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../../core/network/api_client.dart';
import '../../core/notifications/fcm_service.dart';
import '../../core/storage/local_cache.dart';

class AuthState {
  final AppUser? user;
  final bool loading;
  final bool initialized;
  final String? error;

  const AuthState({
    this.user,
    this.loading = false,
    this.initialized = false,
    this.error,
  });

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    AppUser? user,
    bool clearUser = false,
    bool? loading,
    bool? initialized,
    String? error,
    bool clearError = false,
  }) =>
      AuthState(
        user: clearUser ? null : (user ?? this.user),
        loading: loading ?? this.loading,
        initialized: initialized ?? this.initialized,
        error: clearError ? null : (error ?? this.error),
      );
}

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(secureStorageProvider);
  return ApiClient(
    storage: storage,
    onSessionExpired: () {
      ref.read(authProvider.notifier).forceLogout();
    },
    onOfflineFallback: (savedAt, reason) {
      ref.read(offlineStatusProvider.notifier).setOffline(savedAt, reason);
    },
    onOnline: () {
      ref.read(offlineStatusProvider.notifier).setOnline();
    },
  );
});

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

class AuthNotifier extends Notifier<AuthState> {
  StreamSubscription<String>? _tokenSub;

  @override
  AuthState build() {
    ref.onDispose(() => _tokenSub?.cancel());
    Future.microtask(restoreSession);
    return const AuthState();
  }

  Future<void> restoreSession() async {
    final storage = ref.read(secureStorageProvider);
    final token = await storage.getAccessToken();
    final userJson = await storage.getUser();
    if (token != null && token.isNotEmpty && userJson != null) {
      final user = AppUser.fromJson(userJson);
      state = AuthState(user: user, initialized: true);
      await syncFcmToken();
    } else {
      state = const AuthState(initialized: true);
    }
  }

  Future<bool> login(String phone, String password) async {
    final previousUserId = state.user?.id;
    state = state.copyWith(loading: true, clearError: true);
    try {
      final api = ref.read(apiClientProvider);
      final data = await api.post('/auth/login', data: {
        'phone': phone.trim(),
        'password': password,
      }) as Map<String, dynamic>;

      final userJson = data['user'] as Map<String, dynamic>;
      final newUser = AppUser.fromJson(userJson);
      final storage = ref.read(secureStorageProvider);
      if (previousUserId != newUser.id) {
        await LocalCache.clearAll();
      }
      ref.read(offlineStatusProvider.notifier).setOnline();
      await storage.saveSession(
        accessToken: data['access_token'] as String,
        refreshToken: data['refresh_token'] as String,
        userJson: userJson,
      );

      state = AuthState(
        user: newUser,
        initialized: true,
        loading: false,
      );
      await syncFcmToken();
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(loading: false, error: e.toString());
      return false;
    }
  }

  Future<void> markPasswordChanged() async {
    final current = state.user;
    if (current == null) return;
    final updated = current.copyWith(mustChangePassword: false);
    await ref.read(secureStorageProvider).saveUser(updated.toJson());
    state = state.copyWith(user: updated);
  }

  Future<void> logout() async {
    final storage = ref.read(secureStorageProvider);
    final refresh = await storage.getRefreshToken();
    final fcm = await storage.getFcmToken();
    try {
      await ref.read(apiClientProvider).post('/auth/logout', data: {
        'refresh_token': refresh,
        'fcm_token': fcm,
      });
    } catch (_) {}
    await storage.clearSession();
    await LocalCache.clearAll();
    ref.read(offlineStatusProvider.notifier).setOnline();
    _tokenSub?.cancel();
    state = const AuthState(initialized: true);
  }

  void forceLogout() {
    unawaited(LocalCache.clearAll());
    ref.read(offlineStatusProvider.notifier).setOnline();
    state = const AuthState(initialized: true);
  }

  Future<void> syncFcmToken() async {
    if (!state.isAuthenticated) return;
    try {
      // Wait for Firebase initialization to avoid missing tokens on cold start.
      await FcmService.ensureReady();
      final token = await FcmService.getToken();
      if (token != null && token.isNotEmpty) {
        await ref.read(secureStorageProvider).saveFcmToken(token);
        await ref.read(apiClientProvider).post('/auth/fcm-token', data: {
          'fcm_token': token,
          'platform': FcmService.platformName(),
        });
      }
      _tokenSub?.cancel();
      _tokenSub = FcmService.onTokenRefresh().listen((newToken) async {
        try {
          await ref.read(secureStorageProvider).saveFcmToken(newToken);
          await ref.read(apiClientProvider).post('/auth/fcm-token', data: {
            'fcm_token': newToken,
            'platform': FcmService.platformName(),
          });
        } catch (_) {}
      });
    } catch (_) {}
  }
}
