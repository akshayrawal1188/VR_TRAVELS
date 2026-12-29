import 'package:flutter/foundation.dart';

class AppConfig {
  static const String _definedBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_definedBaseUrl.isNotEmpty) {
      return _definedBaseUrl.replaceAll(RegExp(r'/$'), '');
    }
    if (kIsWeb) {
      return 'http://localhost:8080/api/v1';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080/api/v1';
    }
    return 'http://localhost:8080/api/v1';
  }

  static String get admissionFormUrl {
    final api = apiBaseUrl;
    final stripped = api.endsWith('/api/v1')
        ? api.substring(0, api.length - '/api/v1'.length)
        : api;
    return '$stripped/admission-form';
  }

  static const String appName = 'VR Travels';
  static const String currencySymbol = '₹';
}
