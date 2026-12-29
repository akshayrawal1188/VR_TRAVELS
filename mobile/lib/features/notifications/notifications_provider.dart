import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/models.dart';
import '../auth/auth_provider.dart';

final unreadNotificationsProvider = FutureProvider<int>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isAuthenticated) return 0;
  try {
    final data = await ref.read(apiClientProvider).get('/notifications/unread-count')
        as Map<String, dynamic>;
    return (data['unread_count'] as num?)?.toInt() ?? 0;
  } catch (_) {
    return 0;
  }
});

final notificationsListProvider =
    FutureProvider.autoDispose<({List<AppNotification> items, int unread})>(
        (ref) async {
  final userId = ref.watch(authProvider.select((a) => a.user?.id));
  if (userId == null) return (items: const <AppNotification>[], unread: 0);
  final data = await ref.read(apiClientProvider).get('/notifications')
      as Map<String, dynamic>;
  final raw = (data['items'] as List<dynamic>? ?? []);
  final items = raw
      .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
      .toList();
  final unread = (data['unread_count'] as num?)?.toInt() ?? 0;
  return (items: items, unread: unread);
});
