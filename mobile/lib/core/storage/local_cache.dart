import 'dart:convert';
import 'local_cache_stub.dart'
    if (dart.library.io) 'local_cache_io.dart';

export 'local_cache_stub.dart'
    if (dart.library.io) 'local_cache_io.dart'
    show CachedEntry;

/// Stores API GET snapshots locally on the device so pages still load
/// gracefully when the internet drops or the server temporarily fails.
class LocalCache {
  /// Deterministic 64-bit FNV-1a hex hash (no extra crypto package needed).
  static String _hashKey(String raw) {
    var hash = BigInt.parse('cbf29ce484222325', radix: 16);
    final prime = BigInt.parse('100000001b3', radix: 16);
    final mask = (BigInt.one << 64) - BigInt.one;
    for (final byte in utf8.encode(raw)) {
      hash = ((hash ^ BigInt.from(byte)) * prime) & mask;
    }
    return '${hash.toRadixString(16).padLeft(16, '0')}_${raw.length}';
  }

  static Future<void> write(String key, dynamic data) async {
    try {
      final envelope = jsonEncode({
        'saved_at': DateTime.now().toIso8601String(),
        'data': data,
      });
      await platformCacheWrite(_hashKey(key), envelope);
    } catch (_) {
      // Non-serializable payload or disk error — skip safely.
    }
  }

  static Future<CachedEntry?> read(String key) async {
    try {
      final raw = await platformCacheRead(_hashKey(key));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final savedStr = decoded['saved_at']?.toString() ?? '';
      final savedAt = DateTime.tryParse(savedStr) ?? DateTime.now();
      return CachedEntry(data: decoded['data'], savedAt: savedAt);
    } catch (_) {
      return null;
    }
  }

  static Future<void> clearAll() => platformCacheClearAll();
}
