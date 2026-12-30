import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/app_l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common_widgets.dart';
import '../auth/auth_provider.dart';
import 'notifications_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  IconData _iconFor(String type) => switch (type) {
    'FEE_REMINDER' => Icons.notification_important_outlined,
    'PAYMENT_RECEIVED' => Icons.receipt_long_outlined,
    'ADMISSION_NEW' => Icons.person_add_alt_1_outlined,
    'ADMISSION_APPROVED' => Icons.verified_outlined,
    'ROUTE_CHANGED' => Icons.alt_route_outlined,
    _ => Icons.campaign_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notificationsListProvider);
    final l10n = AppL10n(ref.watch(appLanguageProvider));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr('notifications')),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await ref.read(apiClientProvider).post('/notifications/read-all');
              ref.invalidate(notificationsListProvider);
              ref.invalidate(unreadNotificationsProvider);
            },
            icon: const Icon(Icons.done_all, color: Colors.white, size: 18),
            label: Text(
              l10n.tr('read_all'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(notificationsListProvider),
        ),
        data: (result) {
          if (result.items.isEmpty) {
            return EmptyState(
              icon: Icons.notifications_none,
              title: l10n.tr('no_notifications_yet'),
              message: l10n.tr('notifications_empty_msg'),
            );
          }
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(notificationsListProvider);
              ref.invalidate(unreadNotificationsProvider);
            },
            child: ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: result.items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, idx) {
                final n = result.items[idx];
                return Card(
                  color: n.isRead
                      ? Colors.white
                      : AppColors.cream.withValues(alpha: 0.6),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: n.isRead
                          ? AppColors.border.withValues(alpha: 0.4)
                          : AppColors.primary,
                      child: Icon(
                        _iconFor(n.type),
                        color: n.isRead ? AppColors.primary : Colors.white,
                        size: 20,
                      ),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            n.title,
                            style: TextStyle(
                              fontWeight: n.isRead
                                  ? FontWeight.w600
                                  : FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (!n.isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(n.body, style: const TextStyle(fontSize: 13)),
                        const SizedBox(height: 6),
                        Text(
                          Formatters.dateTime(n.createdAt),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    onTap: () async {
                      if (!n.isRead) {
                        await ref
                            .read(apiClientProvider)
                            .post('/notifications/${n.id}/read');
                        ref.invalidate(notificationsListProvider);
                        ref.invalidate(unreadNotificationsProvider);
                      }
                      final route = n.data?['route']?.toString();
                      if (route != null &&
                          route.isNotEmpty &&
                          context.mounted) {
                        context.push(route);
                      }
                    },
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
