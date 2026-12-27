import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/sf_typography.dart';
import '../data/models/trading_models.dart';
import '../data/providers/app_providers.dart';
import '../data/services/push_notification_service.dart';
import 'router/app_router.dart';

/// Root Smart Forex application widget.
class SmartForexApp extends ConsumerStatefulWidget {
  const SmartForexApp({super.key});

  @override
  ConsumerState<SmartForexApp> createState() => _SmartForexAppState();
}

class _SmartForexAppState extends ConsumerState<SmartForexApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final platformRoute = PlatformDispatcher.instance.defaultRouteName.trim();
    if (platformRoute != '/' && platformRoute != '/splash') {
      final sanitized = PushNotificationService.sanitizeRoute(platformRoute);
      if (sanitized == platformRoute) {
        ref.read(pushNotificationServiceProvider).setPendingRoute(sanitized);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(appUpdateProvider.notifier).checkForUpdates();
      _initPushNotifications();
    });
  }

  Future<void> _initPushNotifications() async {
    final push = ref.read(pushNotificationServiceProvider);
    await push.initialize(
      onNavigateRoute: (route) {
        final user = ref.read(authProvider);
        final locked = ref.read(biometricLockProvider).isLocked;
        if (user != null && user.emailVerified && !locked) {
          ref.read(appRouterProvider).go(route);
        } else {
          push.setPendingRoute(route);
        }
      },
      onTokenAvailable: _syncPushToken,
    );
  }

  Future<void> _syncPushToken(String? token) async {
    final user = ref.read(authProvider);
    if (user == null) return;
    final enabled = await ref
        .read(pushNotificationsEnabledProvider.notifier)
        .load();
    if (!enabled) return;
    final push = ref.read(pushNotificationServiceProvider);
    final resolved =
        (token != null && token.isNotEmpty) ? token : await push.refreshFcmToken();
    if (resolved == null || resolved.isEmpty) return;
    final status = await ref
        .read(smartForexRepositoryProvider)
        .registerDeviceToken(token: resolved, platform: push.platformName);
    push.setSyncStatus(status);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(appUpdateProvider.notifier).checkForUpdates();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<UserProfile?>(authProvider, (prev, next) {
      final becameVerified =
          prev != null && !prev.emailVerified && next != null && next.emailVerified;
      if (next != null && (prev?.id != next.id || becameVerified)) {
        final push = ref.read(pushNotificationServiceProvider);
        _syncPushToken(push.currentToken);
      }
    });

    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'Smart Forex',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: SFTypography.darkTheme(),
      routerConfig: router,
    );
  }
}
