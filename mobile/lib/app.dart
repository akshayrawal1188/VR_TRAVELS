import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core/config/app_config.dart';
import 'core/l10n/app_l10n.dart';
import 'core/models/models.dart';
import 'core/network/api_client.dart';
import 'core/notifications/fcm_service.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_provider.dart';
import 'features/notifications/notifications_provider.dart';

class VRTravelsApp extends ConsumerStatefulWidget {
  const VRTravelsApp({super.key});

  @override
  ConsumerState<VRTravelsApp> createState() => _VRTravelsAppState();
}

class _VRTravelsAppState extends ConsumerState<VRTravelsApp>
    with WidgetsBindingObserver {
  Timer? _notifPollTimer;
  int? _lastSeenNotifId;
  int? _trackedUserId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await FcmService.initialize(
        onNotificationReceived: () {
          ref.invalidate(unreadNotificationsProvider);
          ref.invalidate(notificationsListProvider);
        },
        onOpenRoute: (route) {
          if (ref.read(authProvider).isAuthenticated) {
            ref.read(routerProvider).push(route);
          }
        },
      );
      // Sync FCM token once Firebase finishes initializing (fixes cold-start race).
      await ref.read(authProvider.notifier).syncFcmToken();
      _startNotificationPolling();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notifPollTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        ref.read(authProvider).isAuthenticated) {
      unawaited(ref.read(authProvider.notifier).syncFcmToken());
      ref.invalidate(unreadNotificationsProvider);
      ref.invalidate(notificationsListProvider);
      _checkNewNotifications();
    }
  }

  void _startNotificationPolling() {
    _notifPollTimer?.cancel();
    _checkNewNotifications();
    _notifPollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _checkNewNotifications(),
    );
  }

  Future<void> _checkNewNotifications() async {
    final auth = ref.read(authProvider);
    if (!auth.isAuthenticated || auth.user == null) {
      _trackedUserId = null;
      _lastSeenNotifId = null;
      return;
    }

    final userId = auth.user!.id;
    final isFirstFetchForUser = _trackedUserId != userId;

    try {
      final data =
          await ref
                  .read(apiClientProvider)
                  .get('/notifications', query: {'limit': 5, 'offset': 0})
              as Map<String, dynamic>;
      final rawItems = (data['items'] as List<dynamic>? ?? []);
      final items = rawItems
          .map((e) => AppNotification.fromJson(e as Map<String, dynamic>))
          .toList();

      ref.invalidate(unreadNotificationsProvider);

      if (items.isEmpty) {
        _trackedUserId = userId;
        _lastSeenNotifId = 0;
        return;
      }

      final newestId = items.first.id;
      if (isFirstFetchForUser || _lastSeenNotifId == null) {
        _trackedUserId = userId;
        _lastSeenNotifId = newestId;
        return;
      }

      if (newestId > _lastSeenNotifId!) {
        final fresh = items
            .where((n) => n.id > _lastSeenNotifId! && !n.isRead)
            .toList()
            .reversed;
        _lastSeenNotifId = newestId;
        ref.invalidate(notificationsListProvider);
        for (final n in fresh) {
          // If FCM already delivered this alert, let FCM/OS display it (prevents duplicate banner).
          if (FcmService.isFirebaseReady && n.pushStatus == 'SENT') {
            continue;
          }
          await FcmService.showLocalAlert(
            id: n.id,
            title: n.title,
            body: n.body,
            route: n.data?['route']?.toString() ?? '/notifications',
          );
        }
      }
    } catch (_) {
      // Ignore transient poll errors cleanly
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    final auth = ref.watch(authProvider);

    // Handle terminated-app cold start notification deep link once signed in
    if (auth.initialized && auth.isAuthenticated) {
      final pending = FcmService.consumePendingRoute();
      if (pending != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          router.push(pending);
        });
      }
    }

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
        return Column(
          children: [
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: !keyboardOpen,
                child: child,
              ),
            ),
            if (!keyboardOpen) const _OfflineModeBanner(),
            if (!keyboardOpen) const _DevelopedByFooter(),
          ],
        );
      },
    );
  }
}

class _OfflineModeBanner extends ConsumerWidget {
  const _OfflineModeBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(offlineStatusProvider);
    if (!status.isOffline) return const SizedBox.shrink();

    final l10n = AppL10n(ref.watch(appLanguageProvider));
    final savedAt = status.lastSavedAt;
    final timeStr = savedAt != null
        ? ' (${savedAt.hour.toString().padLeft(2, '0')}:${savedAt.minute.toString().padLeft(2, '0')})'
        : '';

    return Material(
      color: AppColors.warningBg,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.accent, width: 0.8),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.cloud_off_rounded, size: 15, color: AppColors.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${l10n.tr('offline_banner')}$timeStr',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.warning,
                ),
              ),
            ),
            InkWell(
              onTap: () {
                ref.read(offlineStatusProvider.notifier).setOnline();
                ref.invalidate(unreadNotificationsProvider);
                ref.invalidate(notificationsListProvider);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  l10n.tr('retry'),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DevelopedByFooter extends ConsumerWidget {
  const _DevelopedByFooter();

  Future<void> _openSite() async {
    try {
      await launchUrl(
        Uri.parse('https://camel-communication.com'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      // Ignore if no browser available
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n(ref.watch(appLanguageProvider));
    return Material(
      color: AppColors.surface,
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppColors.border, width: 0.8),
          ),
        ),
        child: SafeArea(
          top: false,
          child: InkWell(
            onTap: _openSite,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text.rich(
                TextSpan(
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.2,
                  ),
                  children: [
                    TextSpan(text: l10n.tr('developed_by')),
                    const TextSpan(
                      text: 'Camel Communication',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
