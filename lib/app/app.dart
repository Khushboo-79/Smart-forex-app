import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/sf_typography.dart';
import '../data/providers/app_providers.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(appUpdateProvider.notifier).checkForUpdates();
    });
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
