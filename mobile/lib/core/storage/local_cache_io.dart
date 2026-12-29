import 'dart:io';
import 'package:path_provider/path_provider.dart';

class CachedEntry {
  final dynamic data;
  final DateTime savedAt;
  const CachedEntry({required this.data, required this.savedAt});
}

Future<Directory> _cacheDir() async {
  final base = await getApplicationSupportDirectory();
  final dir = Directory('${base.path}${Platform.pathSeparator}vr_travels_cache');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

Future<void> platformCacheWrite(String hashKey, String jsonPayload) async {
  try {
    final dir = await _cacheDir();
    final file = File('${dir.path}${Platform.pathSeparator}$hashKey.json');
    await file.writeAsString(jsonPayload, flush: true);
  } catch (_) {
    // Ignore cache write errors — never disrupt live API requests.
  }
}

Future<String?> platformCacheRead(String hashKey) async {
  try {
    final dir = await _cacheDir();
    final file = File('${dir.path}${Platform.pathSeparator}$hashKey.json');
    if (!await file.exists()) return null;
    return await file.readAsString();
  } catch (_) {
    return null;
  }
}

Future<void> platformCacheClearAll() async {
  try {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}vr_travels_cache');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {
    // Ignore cleanup errors cleanly.
  }
}
