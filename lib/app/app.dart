import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/sf_typography.dart';
import 'router/app_router.dart';

/// Root Smart Forex application widget.
class SmartForexApp extends ConsumerWidget {
  const SmartForexApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
