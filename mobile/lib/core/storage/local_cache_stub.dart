class CachedEntry {
  final dynamic data;
  final DateTime savedAt;
  const CachedEntry({required this.data, required this.savedAt});
}

Future<void> platformCacheWrite(String hashKey, String jsonPayload) async {}
Future<String?> platformCacheRead(String hashKey) async => null;
Future<void> platformCacheClearAll() async {}
