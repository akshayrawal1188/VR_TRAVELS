import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    // Android auto-displays messages that include a `notification` block.
    // For data-only messages, display a local high-priority alert manually.
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android &&
        message.notification == null) {
      final title = message.data['title']?.toString() ?? '';
      final body = message.data['body']?.toString() ?? '';
      if (title.isNotEmpty || body.isNotEmpty) {
        final bgPlugin = FlutterLocalNotificationsPlugin();
        await bgPlugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          ),
        );
        final rawId = int.tryParse(message.data['notification_id']?.toString() ?? '');
        await bgPlugin.show(
          id: rawId ?? message.hashCode,
          title: title.isNotEmpty ? title : 'VR Travels',
          body: body,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'vr_travels_alerts',
              'VR Travels Alerts',
              channelDescription:
                  'Fee reminders, payment confirmations, announcements, and bus route updates',
              importance: Importance.high,
              priority: Priority.high,
              playSound: true,
              enableVibration: true,
            ),
          ),
          payload: message.data['route']?.toString(),
        );
      }
    }
  } catch (e) {
    debugPrint('[FcmService] Background handler error: $e');
  }
}

class FcmService {
  static final FlutterLocalNotificationsPlugin _localPlugin =
      FlutterLocalNotificationsPlugin();
  static Future<void>? _initFuture;
  static bool _firebaseReady = false;
  static bool _localReady = false;
  static String? _pendingRoute;
  static final Set<int> _shownNotificationIds = <int>{};

  static bool get isFirebaseReady => _firebaseReady;

  static String? consumePendingRoute() {
    final route = _pendingRoute;
    _pendingRoute = null;
    return route;
  }

  /// Ensures local notifications + Firebase (when configured) are initialized exactly once.
  static Future<void> initialize({
    void Function()? onNotificationReceived,
    void Function(String route)? onOpenRoute,
  }) {
    _initFuture ??= _doInitialize(
      onNotificationReceived: onNotificationReceived,
      onOpenRoute: onOpenRoute,
    );
    return _initFuture!;
  }

  static Future<void> ensureReady() async {
    final future = _initFuture;
    if (future != null) {
      await future;
    }
  }

  static Future<void> _doInitialize({
    void Function()? onNotificationReceived,
    void Function(String route)? onOpenRoute,
  }) async {
    // 1. Always set up local notifications FIRST so on-device heads-up banners
    //    and Android 13+ notification permissions work even before Firebase keys are added.
    if (!kIsWeb && !_localReady) {
      try {
        const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
        const iosInit = DarwinInitializationSettings();
        await _localPlugin.initialize(
          settings: const InitializationSettings(
            android: androidInit,
            iOS: iosInit,
          ),
          onDidReceiveNotificationResponse: (details) {
            final route = details.payload;
            if (route != null && route.isNotEmpty) {
              onOpenRoute?.call(route);
            }
          },
        );

        const channel = AndroidNotificationChannel(
          'vr_travels_alerts',
          'VR Travels Alerts',
          description: 'Fee reminders, payment confirmations, announcements, and bus route updates',
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        );
        final androidImpl = _localPlugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.createNotificationChannel(channel);
        await androidImpl?.requestNotificationsPermission();
        _localReady = true;
      } catch (e) {
        debugPrint('[FcmService] Local notifications init skipped: $e');
      }
    }

    // 2. Initialize Firebase Cloud Messaging (requires google-services.json / GoogleService-Info.plist).
    try {
      await Firebase.initializeApp();
      _firebaseReady = true;
    } catch (e) {
      debugPrint(
        '[FcmService] Firebase config missing — in-app & local foreground alerts remain active: $e',
      );
      return;
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);
    // Required on iOS so FLTFirebaseMessagingPlugin's willPresent handler shows
    // banners, badges, and sound while the app is open in the foreground.
    await messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // Foreground push message
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      onNotificationReceived?.call();
      final notif = message.notification;
      final title = notif?.title ?? message.data['title']?.toString() ?? '';
      final body = notif?.body ?? message.data['body']?.toString() ?? '';
      final rawId = int.tryParse(message.data['notification_id']?.toString() ?? '');
      final alertId = rawId ?? message.hashCode;

      if (notif != null && !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        // iOS already presents the remote banner natively via
        // setForegroundNotificationPresentationOptions; mark shown so polling won't duplicate it.
        _shownNotificationIds.add(alertId);
        return;
      }

      if (title.isNotEmpty || body.isNotEmpty) {
        await showLocalAlert(
          id: alertId,
          title: title.isNotEmpty ? title : 'VR Travels',
          body: body,
          route: message.data['route']?.toString(),
        );
      }
    });

    // Background notification tap
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      final route = message.data['route']?.toString();
      if (route != null && route.isNotEmpty) {
        onOpenRoute?.call(route);
      }
    });

    // Terminated cold-start notification tap
    final initialMessage = await messaging.getInitialMessage();
    if (initialMessage != null) {
      final route = initialMessage.data['route']?.toString();
      if (route != null && route.isNotEmpty) {
        _pendingRoute = route;
      }
    }
  }

  /// Displays a heads-up notification banner on Android/iOS, deduplicating by notification ID
  /// so Firebase push + live in-app polling never show the same alert twice.
  static Future<void> showLocalAlert({
    required int id,
    required String title,
    required String body,
    String? route,
  }) async {
    if (kIsWeb || !_localReady) return;
    if (!_shownNotificationIds.add(id)) return;
    try {
      await _localPlugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'vr_travels_alerts',
            'VR Travels Alerts',
            channelDescription:
                'Fee reminders, payment confirmations, announcements, and bus route updates',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            presentBanner: true,
            presentList: true,
          ),
        ),
        payload: route,
      );
    } catch (e) {
      debugPrint('[FcmService] Failed to show local alert: $e');
    }
  }

  static Future<String?> getToken() async {
    if (!_firebaseReady) return null;
    try {
      // On iOS, Firebase getToken() fails with `apns-token-not-set` until Apple
      // returns the APNs device token. Wait briefly before requesting FCM token.
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        String? apns = await FirebaseMessaging.instance.getAPNSToken();
        for (var i = 0; i < 10 && (apns == null || apns.isEmpty); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
          apns = await FirebaseMessaging.instance.getAPNSToken();
        }
        if (apns == null || apns.isEmpty) {
          debugPrint('[FcmService] APNs token not ready yet — will retry on resume/refresh.');
          return null;
        }
      }
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      return token;
    } catch (e) {
      debugPrint('[FcmService] getToken failed: $e');
      return null;
    }
  }

  static Stream<String> onTokenRefresh() {
    if (!_firebaseReady) return const Stream.empty();
    // ignore: deprecated_member_use
    return FirebaseMessaging.instance.onTokenRefresh;
  }

  static String platformName() {
    if (kIsWeb) return 'WEB';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'IOS';
    return 'ANDROID';
  }
}
