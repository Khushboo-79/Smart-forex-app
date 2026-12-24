import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_backdrop.dart';
import '../../core/widgets/sf_brand_logo.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/providers/app_providers.dart';

/// Launch splash screen: animates brand identity while checking stored session
/// and onboarding state, then routes to Dashboard, Onboarding, or Login.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic);
    _scaleAnim = Tween<double>(begin: 0.90, end: 1.0).animate(
      CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutBack),
    );
    _animCtrl.forward();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final minDelay = Future<void>.delayed(const Duration(milliseconds: 1600));
    final onboardingFuture =
        ref.read(onboardingProvider.notifier).load();
    final sessionFuture =
        ref.read(authProvider.notifier).restoreSession();

    await Future.wait([minDelay, onboardingFuture, sessionFuture]);
    if (!mounted) return;

    final user = ref.read(authProvider);
    await ref.read(biometricLockProvider.notifier).load(hasSession: user != null);
    if (!mounted) return;

    final bio = ref.read(biometricLockProvider);
    final onboardingDone = ref.read(onboardingProvider);

    if (user != null) {
      if (bio.isLocked) {
        context.go('/unlock');
      } else if (!user.emailVerified) {
        context.go('/verify');
      } else {
        final target =
            ref.read(pushNotificationServiceProvider).consumePendingRoute() ??
            '/home';
        context.go(target);
      }
    } else if (!onboardingDone) {
      context.go('/onboarding');
    } else {
      context.go('/login');
    }
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SFBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
            child: Column(
              children: [
                const Spacer(flex: 2),
                FadeTransition(
                  opacity: _fadeAnim,
                  child: ScaleTransition(
                    scale: _scaleAnim,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                SFColors.accentCyan.withValues(alpha: 0.22),
                                SFColors.accent.withValues(alpha: 0.08),
                                Colors.transparent,
                              ],
                            ),
                            border: Border.all(
                              color: SFColors.accentCyan.withValues(alpha: 0.28),
                            ),
                          ),
                          child: const SFBrandLogo(
                            iconSize: 48,
                            showWordmark: false,
                          ),
                        ),
                        const SizedBox(height: 22),
                        const SFBrandLogo(
                          iconSize: 0,
                          showWordmark: true,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'DUAL-AI CARRY & NATIVE TRADING TERMINAL',
                          textAlign: TextAlign.center,
                          style: SFTypography.eyebrow(
                            color: SFColors.accentCyan,
                          ),
                        ),
                        const SizedBox(height: 16),
                        const SFBatchPill(
                          label: '56 GLOBAL MARKETS · ZERO WEBVIEW',
                          color: SFColors.good,
                          leading: SFLiveDot(size: 6),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(flex: 3),
                SizedBox(
                  width: 160,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: LinearProgressIndicator(
                      minHeight: 3.5,
                      backgroundColor: SFColors.hairline,
                      valueColor: const AlwaysStoppedAnimation(
                        SFColors.accentCyan,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Connecting to live market desk...',
                  style: SFTypography.caption(color: SFColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
