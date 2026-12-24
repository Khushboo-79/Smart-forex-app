import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Top-level FCM handler required when the app is in background or terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

/// Manages Firebase Cloud Messaging + Android high-priority local heads-up alerts
/// for deposits, trade P/L closes, AI executions, and price/risk alerts.
class PushNotificationService {
  static const String channelId = 'smartforex_alerts';
  static const String channelName = 'Money & Safety Alerts';
  static const String channelDescription =
      'Notifications for deposits, withdrawals, margin guards, and risk/price alerts.';

  static const String tradesChannelId = 'smartforex_trades';
  static const String tradesChannelName = 'Trade Executions & Closes';
  static const String tradesChannelDescription =
      'Notifications when trades open, close with profit/loss, or execute in batches.';

  static const Set<String> _allowedRoutes = {
    '/home',
    '/markets',
    '/trade',
    '/ai',
    '/wallet',
    '/account',
  };

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedSub;
  StreamSubscription<String>? _onTokenRefreshSub;

  bool _initialized = false;
  String? _currentToken;
  String? _pendingRoute;

  String? get currentToken => _currentToken;

  String get platformName => !kIsWeb && Platform.isIOS ? 'ios' : 'android';

  void setPendingRoute(String route) {
    _pendingRoute = sanitizeRoute(route);
  }

  String? consumePendingRoute() {
    final route = _pendingRoute;
    _pendingRoute = null;
    return route;
  }

  /// Triggers FCM registration manually when re-enabling push notifications.
  Future<void> triggerRegister() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      await FirebaseMessaging.instance.register();
    } catch (_) {}
  }

  static const Set<String> _tradeEvents = {
    'trade_closed',
    'ai_trade_opened',
    'trade_batch',
  };

  static const Set<String> _alertEvents = {
    'deposit_credited',
    'withdrawal_status',
    'price_alert',
    'value_alert',
    'margin_closeout',
    'crash_shield',
  };

  /// Validates deep-link routes arriving from FCM `data['route']` or `data['event']`.
  static String sanitizeRoute(Object? raw, {Object? event}) {
    final s = (raw ?? '').toString().trim();
    if (_allowedRoutes.contains(s)) return s;
    final ev = (event ?? '').toString().trim().toLowerCase();
    return switch (ev) {
      'trade_closed' || 'ai_trade_opened' || 'trade_batch' || 'price_alert' =>
        '/trade',
      'deposit_credited' || 'withdrawal_status' || 'margin_closeout' =>
        '/wallet',
      'value_alert' || 'crash_shield' => '/ai',
      _ when ev.startsWith('trade_') => '/trade',
      _ => '/home',
    };
  }

  /// Resolves the Android notification channel for a foreground FCM message.
  static String resolveChannelId(RemoteMessage message) {
    final explicit =
        (message.notification?.android?.channelId ??
                message.data['channel_id'] ??
                message.data['channel'])
            ?.toString()
            .trim();
    if (explicit == tradesChannelId || explicit == channelId) {
      return explicit!;
    }
    final ev = (message.data['event'] ?? '').toString().trim().toLowerCase();
    if (_alertEvents.contains(ev)) return channelId;
    if (_tradeEvents.contains(ev) || ev.startsWith('trade_')) {
      return tradesChannelId;
    }
    return channelId;
  }

  /// Initializes Firebase, local notification channel, permissions, and listeners.
  Future<void> initialize({
    required void Function(String route) onNavigateRoute,
    required Future<void> Function(String token) onTokenAvailable,
  }) async {
    if (_initialized) return;
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _initialized = true;
      return;
    }

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: iosInit,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (details) {
          onNavigateRoute(sanitizeRoute(details.payload));
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.high,
        ),
      );
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          tradesChannelId,
          tradesChannelName,
          description: tradesChannelDescription,
          importance: Importance.high,
        ),
      );
      await androidPlugin?.requestNotificationsPermission();

      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      _onMessageSub = FirebaseMessaging.onMessage.listen(_showForegroundAlert);
      _onOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        onNavigateRoute(
          sanitizeRoute(message.data['route'], event: message.data['event']),
        );
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null) {
        onNavigateRoute(
          sanitizeRoute(
            initialMsg.data['route'],
            event: initialMsg.data['event'],
          ),
        );
      }

      _onTokenRefreshSub = messaging.onRegistered.listen((newToken) async {
        if (newToken.isEmpty) return;
        _currentToken = newToken;
        await onTokenAvailable(newToken);
      });
      await messaging.register();

      _initialized = true;
    } catch (e) {
      debugPrint('PushNotificationService init skipped: $e');
    }
  }

  Future<void> _showForegroundAlert(RemoteMessage message) async {
    final title =
        message.notification?.title ??
        message.data['title']?.toString() ??
        'Smart Forex';
    final body =
        message.notification?.body ?? message.data['body']?.toString() ?? '';
    if (body.isEmpty && message.notification == null) return;

    final route = sanitizeRoute(
      message.data['route'],
      event: message.data['event'],
    );
    final targetChannelId = resolveChannelId(message);
    final isTradeChannel = targetChannelId == tradesChannelId;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        targetChannelId,
        isTradeChannel ? tradesChannelName : channelName,
        channelDescription: isTradeChannel
            ? tradesChannelDescription
            : channelDescription,
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.private,
        icon: '@mipmap/ic_launcher',
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    final id = message.messageId?.hashCode ?? DateTime.now().millisecond;
    await _localNotifications.show(id, title, body, details, payload: route);
  }

  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    await _onOpenedSub?.cancel();
    await _onTokenRefreshSub?.cancel();
  }
}
