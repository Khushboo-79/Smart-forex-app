import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/widgets/sf_backdrop.dart';
import '../../data/providers/app_providers.dart';
import '../../features/account/account_screen.dart';
import '../../features/ai_trading/ai_trading_screen.dart';
import '../../features/auth/auth_screens.dart';
import '../../features/briefing/briefing_screen.dart';
import '../../features/info_support/info_screens.dart';
import '../../features/markets/markets_screen.dart';
import '../../features/onboarding/onboarding_screen.dart';
import '../../features/splash/splash_screen.dart';
import '../../features/trade_terminal/trade_terminal_screen.dart';
import '../../features/updates/app_update_sheet.dart';
import '../../features/wallet/wallet_screen.dart';

class _AuthRouterRefresh extends ChangeNotifier {
  _AuthRouterRefresh(Ref ref) {
    ref.listen(authProvider, (_, _) => notifyListeners());
    ref.listen(biometricLockProvider, (_, _) => notifyListeners());
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    overridePlatformDefaultLocation: true,
    refreshListenable: refresh,
    redirect: (context, state) {
      final user = ref.read(authProvider);
      final bio = ref.read(biometricLockProvider);
      final loc = state.matchedLocation;
      if (loc == '/splash') {
        return null;
      }

      final isProtected =
          loc == '/markets' ||
          loc == '/trade' ||
          loc == '/ai' ||
          loc == '/wallet' ||
          loc == '/account' ||
          loc == '/home' ||
          loc == '/verify' ||
          loc == '/unlock';

      if (user == null && isProtected) {
        return '/login';
      }
      if (user != null && bio.isLocked) {
        return loc == '/unlock' ? null : '/unlock';
      }
      if (user != null && loc == '/unlock' && !bio.isLocked) {
        return user.emailVerified
            ? (ref.read(pushNotificationServiceProvider).consumePendingRoute() ??
                '/home')
            : '/verify';
      }
      if (user != null && !user.emailVerified) {
        const allowedUnverified = {
          '/verify',
          '/contact',
          '/guide',
          '/about',
          '/privacy',
          '/forgot',
        };
        if (!allowedUnverified.contains(loc)) {
          return '/verify';
        }
        return null;
      }
      if (user != null &&
          user.emailVerified &&
          (loc == '/verify' ||
              loc == '/' ||
              loc == '/login' ||
              loc == '/register' ||
              loc == '/onboarding')) {
        return ref.read(pushNotificationServiceProvider).consumePendingRoute() ??
            '/home';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/unlock',
        builder: (_, _) => const BiometricUnlockScreen(),
      ),
      GoRoute(path: '/verify', builder: (_, _) => const VerifyEmailScreen()),
      GoRoute(
        path: '/',
        builder: (_, _) => const BriefingScreen(embeddedInShell: false),
      ),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/forgot', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/guide', builder: (_, _) => const GuideScreen()),
      GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
      GoRoute(path: '/contact', builder: (_, _) => const ContactScreen()),
      GoRoute(path: '/privacy', builder: (_, _) => const PrivacyScreen()),
      GoRoute(path: '/account', builder: (_, _) => const AccountScreen()),
      ShellRoute(
        builder: (context, state, child) =>
            _MainTradingShell(location: state.matchedLocation, child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (_, _) => const BriefingScreen(embeddedInShell: true),
          ),
          GoRoute(path: '/markets', builder: (_, _) => const MarketsScreen()),
          GoRoute(
            path: '/trade',
            builder: (_, _) => const TradeTerminalScreen(),
          ),
          GoRoute(path: '/ai', builder: (_, _) => const AiTradingScreen()),
          GoRoute(path: '/wallet', builder: (_, _) => const WalletScreen()),
        ],
      ),
    ],
  );
});

class _MainTradingShell extends ConsumerStatefulWidget {
  const _MainTradingShell({required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  ConsumerState<_MainTradingShell> createState() => _MainTradingShellState();
}

class _MainTradingShellState extends ConsumerState<_MainTradingShell> {
  static const _tabs = [
    ('/home', 'Dashboard', Icons.dashboard_outlined, Icons.dashboard_rounded),
    ('/markets', 'Markets', Icons.show_chart_rounded, Icons.show_chart_rounded),
    (
      '/trade',
      'Trade',
      Icons.candlestick_chart_outlined,
      Icons.candlestick_chart_rounded,
    ),
    ('/ai', 'AI', Icons.auto_awesome_outlined, Icons.auto_awesome_rounded),
    (
      '/wallet',
      'Wallet',
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet_rounded,
    ),
  ];

  late final List<String> _tabHistory;
  bool _handlingBack = false;
  DateTime? _lastBackPressedAt;

  @override
  void initState() {
    super.initState();
    final initial = _tabs[_currentIndex].$1;
    _tabHistory = initial == '/home' ? ['/home'] : ['/home', initial];
  }

  @override
  void didUpdateWidget(covariant _MainTradingShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _tabs[_currentIndex].$1;
    if (_handlingBack) {
      _handlingBack = false;
      return;
    }
    if (_tabHistory.isEmpty || _tabHistory.last != next) {
      _tabHistory.add(next);
      if (_tabHistory.length > 20) {
        _tabHistory.removeAt(0);
      }
    }
  }

  int get _currentIndex {
    final idx = _tabs.indexWhere((t) => widget.location.startsWith(t.$1));
    return idx < 0 ? 0 : idx;
  }

  @override
  Widget build(BuildContext context) {
    final current = _currentIndex;
    final topInset = MediaQuery.paddingOf(context).top;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tabHistory.length > 1) {
          _tabHistory.removeLast();
          final prev = _tabHistory.last;
          _handlingBack = true;
          context.go(prev);
          return;
        }
        if (current != 0) {
          _tabHistory
            ..clear()
            ..add('/home');
          _handlingBack = true;
          context.go('/home');
          return;
        }
        final now = DateTime.now();
        if (_lastBackPressedAt != null &&
            now.difference(_lastBackPressedAt!) < const Duration(seconds: 2)) {
          SystemNavigator.pop();
          return;
        }
        _lastBackPressedAt = now;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Press back again to exit Smart Forex'),
              duration: Duration(seconds: 2),
            ),
          );
      },
      child: Scaffold(
        extendBody: true,
        body: SFBackdrop(
          child: Column(
            children: [
              Container(
                height: topInset,
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Color(0xF00A0F19),
                  border: Border(
                    bottom: BorderSide(color: SFColors.glassBorder, width: 0.7),
                  ),
                ),
              ),
              const _TopAlertBanner(),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: widget.child,
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: RepaintBoundary(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              0,
              14,
              MediaQuery.paddingOf(context).bottom + 10,
            ),
            child: Container(
              height: 62,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFA181E2E), Color(0xFA0E121D)],
                ),
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: const Color(0x2BFFFFFF)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x99000000),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(_tabs.length, (i) {
                  final tab = _tabs[i];
                  final active = i == current;
                  final activeColor = tab.$1 == '/ai'
                      ? SFColors.actorAi
                      : SFColors.accentCyan;

                  return Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(100),
                      onTap: () => context.go(tab.$1),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            active ? tab.$4 : tab.$3,
                            size: 21,
                            color: active ? activeColor : SFColors.muted,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tab.$2,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: active ? activeColor : SFColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopAlertBanner extends ConsumerStatefulWidget {
  const _TopAlertBanner();

  @override
  ConsumerState<_TopAlertBanner> createState() => _TopAlertBannerState();
}

class _TopAlertBannerState extends ConsumerState<_TopAlertBanner> {
  final Set<String> _dismissedAlertIds = {};
  bool _forcedPromptShown = false;

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(liveAccountSummaryProvider).asData?.value;
    final briefing = ref.watch(engineBriefingProvider).asData?.value;
    final alerts = ref.watch(priceAlertsProvider).asData?.value ?? const [];
    final updateState = ref.watch(appUpdateProvider);
    final triggeredAlert = alerts
        .where((a) => a.isTriggered && !_dismissedAlertIds.contains(a.id))
        .firstOrNull;

    if (updateState.hasAvailableUpdate &&
        updateState.info!.isRequired &&
        !_forcedPromptShown) {
      _forcedPromptShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openAppUpdateSheet(context);
      });
    }

    String? bannerText;
    Color bannerColor = SFColors.riskAmber;
    IconData bannerIcon = Icons.warning_amber_rounded;
    VoidCallback? onDismissBanner;
    VoidCallback? onTapBanner;

    if (account != null && account.isNearNegativeBalanceProtection) {
      bannerText =
          'Margin Guard: Equity near 20% closeout limit (\$${account.equity.toStringAsFixed(2)})';
      bannerColor = SFColors.critical;
      bannerIcon = Icons.shield_outlined;
      onTapBanner = () => context.go('/wallet');
    } else if (briefing != null && briefing.fearIndexVix >= 35) {
      bannerText =
          'Crash Shield Active (VIX ${briefing.fearIndexVix.toStringAsFixed(1)}): AI trades paused';
      bannerColor = SFColors.riskAmber;
      bannerIcon = Icons.security_rounded;
      onTapBanner = () => context.go('/ai');
    } else if (triggeredAlert != null) {
      bannerText =
          'Price Alert Hit: ${triggeredAlert.symbol} crossed ${triggeredAlert.direction} ${triggeredAlert.price.toStringAsFixed(triggeredAlert.decimals)}';
      bannerColor = SFColors.accentCyan;
      bannerIcon = Icons.notifications_active_rounded;
      onTapBanner = () {
        ref.read(selectedSymbolProvider.notifier).select(triggeredAlert.symbol);
        context.go('/trade');
      };
      onDismissBanner = () => setState(() {
        _dismissedAlertIds.add(triggeredAlert.id);
      });
    } else if (updateState.shouldShowBanner) {
      final info = updateState.info!;
      bannerText =
          'Update v${info.latestVersion} available · Tap to download & install';
      bannerColor = SFColors.good;
      bannerIcon = Icons.system_update_rounded;
      onTapBanner = () => openAppUpdateSheet(context);
      if (!info.isRequired) {
        onDismissBanner = () =>
            ref.read(appUpdateProvider.notifier).dismissCurrentBanner();
      }
    }

    if (bannerText == null) return const SizedBox.shrink();

    return Material(
      color: bannerColor.withValues(alpha: 0.16),
      child: InkWell(
        onTap: onTapBanner,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: bannerColor.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(bannerIcon, size: 16, color: bannerColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  bannerText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: bannerColor,
                  ),
                ),
              ),
              if (onDismissBanner != null)
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                  onPressed: onDismissBanner,
                  icon: Icon(Icons.close_rounded, size: 16, color: bannerColor),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
