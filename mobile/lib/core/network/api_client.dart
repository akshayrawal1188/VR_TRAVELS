import 'dart:async';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../config/app_config.dart';
import '../storage/local_cache.dart';
import '../storage/secure_storage.dart';

class OfflineStatus {
  final bool isOffline;
  final DateTime? lastSavedAt;
  final String? reason;

  const OfflineStatus({
    this.isOffline = false,
    this.lastSavedAt,
    this.reason,
  });
}

class OfflineStatusNotifier extends Notifier<OfflineStatus> {
  @override
  OfflineStatus build() => const OfflineStatus();

  void setOffline(DateTime savedAt, String reason) {
    if (!state.isOffline || state.lastSavedAt != savedAt || state.reason != reason) {
      state = OfflineStatus(isOffline: true, lastSavedAt: savedAt, reason: reason);
    }
  }

  void setOnline() {
    if (state.isOffline) {
      state = const OfflineStatus();
    }
  }
}

final offlineStatusProvider =
    NotifierProvider<OfflineStatusNotifier, OfflineStatus>(OfflineStatusNotifier.new);

class ApiException implements Exception {
  final String message;
  final int statusCode;
  final String errorCode;

  const ApiException({
    required this.message,
    this.statusCode = 0,
    this.errorCode = 'ERROR',
  });

  @override
  String toString() => message;
}

class ApiClient {
  final SecureStorageService storage;
  final void Function()? onSessionExpired;
  final void Function(DateTime savedAt, String reason)? onOfflineFallback;
  final void Function()? onOnline;
  late final Dio dio;
  Completer<bool>? _refreshCompleter;

  ApiClient({
    required this.storage,
    this.onSessionExpired,
    this.onOfflineFallback,
    this.onOnline,
  }) {
    dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 25),
        headers: {'Accept': 'application/json'},
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final isAuthEndpoint = options.path.contains('/auth/login') ||
              options.path.contains('/auth/refresh');
          if (!isAuthEndpoint) {
            final token = await storage.getAccessToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          handler.next(options);
        },
        onError: (error, handler) async {
          final status = error.response?.statusCode;
          final path = error.requestOptions.path;
          final alreadyRetried = error.requestOptions.extra['retried'] == true;

          if (status == 401 &&
              !alreadyRetried &&
              !path.contains('/auth/login') &&
              !path.contains('/auth/refresh')) {
            final refreshed = await _refreshToken();
            if (refreshed) {
              final newToken = await storage.getAccessToken();
              error.requestOptions.headers['Authorization'] = 'Bearer $newToken';
              error.requestOptions.extra['retried'] = true;
              try {
                final retryResponse = await dio.fetch(error.requestOptions);
                return handler.resolve(retryResponse);
              } on DioException catch (e) {
                return handler.next(e);
              }
            } else {
              onSessionExpired?.call();
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  Future<bool> _refreshToken() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    _refreshCompleter = Completer<bool>();
    try {
      final refresh = await storage.getRefreshToken();
      if (refresh == null || refresh.isEmpty) {
        _refreshCompleter!.complete(false);
        return false;
      }
      final resp = await Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl)).post(
        '/auth/refresh',
        data: {'refresh_token': refresh},
      );
      if (resp.data is! Map<String, dynamic> || resp.data['data'] is! Map<String, dynamic>) {
        await storage.clearSession();
        _refreshCompleter!.complete(false);
        return false;
      }
      final data = resp.data['data'] as Map<String, dynamic>;
      await storage.updateTokens(
        accessToken: data['access_token'] as String,
        refreshToken: data['refresh_token'] as String,
      );
      _refreshCompleter!.complete(true);
      return true;
    } catch (_) {
      await storage.clearSession();
      _refreshCompleter!.complete(false);
      return false;
    } finally {
      _refreshCompleter = null;
    }
  }

  bool _isCacheableGet(String path) {
    return !path.contains('/auth/') &&
        !path.contains('/health') &&
        !path.contains('/pdf') &&
        !path.contains('/export');
  }

  Future<String> _cacheKeyFor(String path, Map<String, dynamic>? query) async {
    String userScope = 'anon';
    try {
      final user = await storage.getUser();
      if (user != null && user['id'] != null) {
        userScope = 'u${user['id']}';
      }
    } catch (_) {}
    final sortedParams = (query ?? const {})
        .entries
        .map((e) => '${e.key}=${e.value}')
        .toList()
      ..sort();
    return '$userScope|$path?${sortedParams.join('&')}';
  }

  bool _shouldFallbackToCache(ApiException err) {
    return err.errorCode == 'NETWORK_ERROR' ||
        err.errorCode == 'TIMEOUT' ||
        err.errorCode == 'INVALID_RESPONSE' ||
        err.statusCode >= 500;
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    final cacheable = _isCacheableGet(path);
    final cacheKey = cacheable ? await _cacheKeyFor(path, query) : '';

    try {
      final resp = await dio.get(path, queryParameters: query);
      final unwrapped = _unwrap(resp);
      onOnline?.call();
      if (cacheable && unwrapped != null) {
        unawaited(LocalCache.write(cacheKey, unwrapped));
      }
      return unwrapped;
    } on ApiException catch (e) {
      if (cacheable && _shouldFallbackToCache(e)) {
        final cached = await LocalCache.read(cacheKey);
        if (cached != null) {
          onOfflineFallback?.call(cached.savedAt, e.errorCode);
          return cached.data;
        }
      }
      rethrow;
    } on DioException catch (e) {
      final apiErr = _toApiException(e);
      if (cacheable && _shouldFallbackToCache(apiErr)) {
        final cached = await LocalCache.read(cacheKey);
        if (cached != null) {
          onOfflineFallback?.call(cached.savedAt, apiErr.errorCode);
          return cached.data;
        }
      }
      throw apiErr;
    }
  }

  Future<dynamic> post(
    String path, {
    dynamic data,
    String? idempotencyKey,
  }) async {
    try {
      final options = idempotencyKey != null
          ? Options(headers: {'Idempotency-Key': idempotencyKey})
          : null;
      final resp = await dio.post(path, data: data, options: options);
      return _unwrap(resp);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<dynamic> patch(String path, {dynamic data}) async {
    try {
      final resp = await dio.patch(path, data: data);
      return _unwrap(resp);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<dynamic> put(String path, {dynamic data}) async {
    try {
      final resp = await dio.put(path, data: data);
      return _unwrap(resp);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<dynamic> delete(String path, {dynamic data}) async {
    try {
      final resp = await dio.delete(path, data: data);
      return _unwrap(resp);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<({Uint8List bytes, String filename, String contentType})>
      downloadBytes(String path, {Map<String, dynamic>? query}) async {
    try {
      final resp = await dio.get<List<int>>(
        path,
        queryParameters: query,
        options: Options(responseType: ResponseType.bytes),
      );
      final cd = resp.headers.value('content-disposition') ?? '';
      final match = RegExp(r'filename="?([^";]+)"?').firstMatch(cd);
      final filename = match?.group(1) ?? 'vr_travels_download';
      final ct = resp.headers.value('content-type') ?? 'application/octet-stream';
      return (
        bytes: Uint8List.fromList(resp.data ?? const []),
        filename: filename,
        contentType: ct,
      );
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<dynamic> uploadFile(
    String path, {
    required String fieldName,
    required String filePath,
    String? fileName,
  }) async {
    try {
      final form = FormData.fromMap({
        fieldName: await MultipartFile.fromFile(filePath, filename: fileName),
      });
      final resp = await dio.post(path, data: form);
      return _unwrap(resp);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  dynamic _unwrap(Response resp) {
    final body = resp.data;
    if (body is Map<String, dynamic>) {
      if (body['success'] == false) {
        throw ApiException(
          message: body['message']?.toString() ?? 'Request failed.',
          statusCode: resp.statusCode ?? 400,
          errorCode: body['error_code']?.toString() ?? 'ERROR',
        );
      }
      return body['data'];
    }
    throw ApiException(
      message: 'Server returned an unexpected response. Please try again.',
      statusCode: resp.statusCode ?? 0,
      errorCode: 'INVALID_RESPONSE',
    );
  }

  ApiException _toApiException(DioException e) {
    final resp = e.response;
    if (resp?.data is Map<String, dynamic>) {
      final map = resp!.data as Map<String, dynamic>;
      return ApiException(
        message: map['message']?.toString() ?? 'Something went wrong.',
        statusCode: resp.statusCode ?? 0,
        errorCode: map['error_code']?.toString() ?? 'ERROR',
      );
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return const ApiException(
        message: 'Connection timed out. Please check your internet or API server.',
        errorCode: 'TIMEOUT',
      );
    }
    if (e.type == DioExceptionType.connectionError) {
      return const ApiException(
        message: 'Cannot reach VR Travels server. Check API URL and network.',
        errorCode: 'NETWORK_ERROR',
      );
    }
    return ApiException(
      message: e.message ?? e.error?.toString() ?? 'Unexpected network error.',
      statusCode: resp?.statusCode ?? 0,
    );
  }
}

final secureStorageProvider = Provider<SecureStorageService>(
  (ref) => SecureStorageService(),
);
