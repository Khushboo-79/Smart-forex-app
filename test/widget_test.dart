import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_forex/app/app.dart';
import 'package:smart_forex/data/models/ai_models.dart';
import 'package:smart_forex/data/models/market_models.dart';
import 'package:smart_forex/data/models/trading_models.dart';
import 'package:smart_forex/data/providers/app_providers.dart';
import 'package:smart_forex/data/repositories/remote_smart_forex_repository.dart';
import 'package:smart_forex/data/repositories/smart_forex_repository.dart';
import 'package:smart_forex/data/services/app_update_service.dart';
import 'package:smart_forex/data/services/push_notification_service.dart';
import 'package:smart_forex/features/ai_trading/ai_trading_screen.dart';

class _FakeUpdateService extends AppUpdateService {
  @override
  Future<(String, int)> readInstalledVersion() async => ('1.0.0', 1);

  @override
  Future<AppUpdateInfo?> fetchUpdateInfo({
    required String currentVersion,
    required int currentBuild,
  }) async {
    return AppUpdateInfo.fromJson(
      const {
        'latest_version': '1.2.0',
        'latest_build': 5,
        'min_supported_build': 1,
        'force_update': false,
        'apk_url':
            'https://github.com/Khushboo-79/Smart-forex-app/releases/latest/download/app-release.apk',
        'sha256':
            'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
        'notes': 'New live alerts and chart zoom upgrade.',
      },
      currentVersion: currentVersion,
      currentBuild: currentBuild,
    );
  }
}

class _UnverifiedRegisterRepo extends MockSmartForexRepository {
  @override
  Future<UserProfile> register({
    required String name,
    required String email,
    String? mobile,
    required String password,
  }) async {
    final user = await super.register(
      name: name,
      email: email,
      mobile: mobile,
      password: password,
    );
    return user.copyWith(emailVerified: false);
  }
}

void main() {
  test(
    'MockSmartForexRepository provides 56 markets and proportional candles',
    () async {
      final repo = MockSmartForexRepository();
      addTearDown(repo.dispose);

      expect(repo.currentMarketsSnapshot().length, 56);
      final usdjpy = repo
          .currentMarketsSnapshot()
          .firstWhere((m) => m.symbol == 'USDJPY');
      expect(usdjpy.spreadPips, closeTo(1.4, 0.2));
      final briefing = await repo.fetchEngineBriefing();
      expect(briefing.totalMarkets, 56);
      expect(briefing.centralBankRates.length, 8);
      expect(briefing.confidencePct, 85);

      for (final sym in ['AUDUSD', 'XAUUSD', 'BTCUSD']) {
        final bars = await repo.fetchCandles(sym, ChartTimeframe.h1);
        expect(bars.length, 72);
        final minLow = bars.map((b) => b.low).reduce((a, b) => a < b ? a : b);
        final maxHigh = bars.map((b) => b.high).reduce((a, b) => a > b ? a : b);
        expect(maxHigh - minLow, greaterThan(0));
      }
    },
  );

  testWidgets(
    'SmartForexApp flows Splash -> Onboarding -> Login -> Dashboard and trading tabs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = MockSmartForexRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            smartForexRepositoryProvider.overrideWithValue(repo),
            onboardingProvider.overrideWith(
              () => OnboardingNotifier(persist: false),
            ),
            biometricLockProvider.overrideWith(
              () => BiometricLockNotifier(persist: false),
            ),
            appUpdateProvider.overrideWith(
              () => AppUpdateNotifier(enableAutoCheck: false),
            ),
          ],
          child: const SmartForexApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));

      // 1. Splash screen
      expect(
        find.text('DUAL-AI CARRY & NATIVE TRADING TERMINAL'),
        findsOneWidget,
      );

      // 2. Transitions to Onboarding screens after splash delay
      await tester.pump(const Duration(milliseconds: 1700));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Skip'), findsOneWidget);
      expect(find.textContaining('56 global markets.'), findsOneWidget);

      // Step through all 4 onboarding slides
      for (int i = 0; i < 3; i++) {
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Continue to Sign In'), findsOneWidget);

      // 3. Transitions to Login screen
      await tester.tap(find.text('Continue to Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('WELCOME BACK'), findsOneWidget);
      expect(find.text('Sign in to your account.'), findsOneWidget);

      // 4. Removed buttons must stay hidden; Open Account <-> Sign In navigation works cleanly
      expect(
        find.text('Preview Practice Terminal (\$10,000)'),
        findsNothing,
      );
      expect(find.text('View onboarding tour'), findsNothing);
      expect(find.text('Live market briefing'), findsNothing);
      await tester.tap(find.text("Don't have an account? Open account"));
      await tester.pumpAndSettle();
      expect(find.text('OPEN ACCOUNT'), findsOneWidget);
      await tester.tap(find.text('Already have an account? Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to your account.'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'trader@smartforex.online',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'password123',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('AI MARKET BRIEFING'), findsOneWidget);
      expect(find.text('AI Trading'), findsOneWidget);
      expect(find.text('Manual Trading'), findsOneWidget);
      expect(find.text('Add Funds'), findsOneWidget);
      expect(find.text('Practice Funds'), findsOneWidget);

      // Scroll Dashboard to verify G10 Carry Chart & vector flag badges render cleanly
      await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -1400));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('What each currency pays today'), findsOneWidget);
      expect(find.text('AUD'), findsOneWidget);
      expect(find.text('JPY'), findsOneWidget);

      // 5. Navigate to Markets tab, then Trade, and verify system Back returns tab-by-tab
      await tester.tap(find.byIcon(Icons.show_chart_rounded).last);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('56 GLOBAL MARKETS'), findsOneWidget);
      expect(find.text('EURUSD'), findsOneWidget);

      await tester.tap(find.text('Trade'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('TRADER SENTIMENT'), findsOneWidget);

      // System Back from Trade -> returns to Markets
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('56 GLOBAL MARKETS'), findsOneWidget);

      // System Back from Markets -> returns to Dashboard
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('AI MARKET BRIEFING'), findsOneWidget);

      // Navigate back to Markets to continue existing flow
      await tester.tap(find.byIcon(Icons.show_chart_rounded).last);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('56 GLOBAL MARKETS'), findsOneWidget);

      // 6. Navigate to Trade tab
      await tester.tap(find.text('Trade'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('SELL'), findsOneWidget);
      expect(find.text('BUY'), findsAtLeastNWidgets(1));
      expect(find.text('TRADER SENTIMENT'), findsOneWidget);
      expect(find.text('EMA 20'), findsOneWidget);
      expect(find.text('SMA 50'), findsOneWidget);
      expect(find.text('RSI 14'), findsOneWidget);

      // Toggle SMA 50 & RSI 14 indicators and verify interactive SL/TP chart handles
      await tester.tap(find.text('SMA 50'));
      await tester.tap(find.text('RSI 14'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('SL ↕'), findsOneWidget);
      expect(find.text('TP ↕'), findsOneWidget);

      // Place a BUY order (verify margin/pip preview) and confirm ticket closes
      await tester.tap(find.text('BUY').first);
      await tester.pumpAndSettle();
      expect(find.text('Est. Margin (5x)'), findsOneWidget);
      expect(find.text('Pip Value'), findsOneWidget);
      expect(find.text('Confirm Buy 0.10 AUDUSD'), findsOneWidget);
      await tester.tap(find.text('Confirm Buy 0.10 AUDUSD'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Buy 0.10 AUDUSD'), findsNothing);
      expect(find.text('Edit SL/TP'), findsAtLeastNWidgets(1));
      expect(find.text('Reverse'), findsAtLeastNWidgets(1));
      expect(find.text('Close All'), findsOneWidget);

      // Open Price Alerts sheet and create an alert
      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      await tester.pumpAndSettle();
      expect(find.text('AUDUSD Price Alerts'), findsOneWidget);
      await tester.tap(find.text('Set Alert'));
      await tester.pumpAndSettle();
      expect(find.text('ABOVE'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      // 7. Navigate to AI tab
      await tester.tap(find.byIcon(Icons.auto_awesome_outlined));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('DUAL-AI CARRY ENGINE'), findsOneWidget);
      expect(find.text('AI Trading'), findsAtLeastNWidgets(1));
      expect(find.text('Manual Trading'), findsOneWidget);
      expect(find.text('Conservative'), findsOneWidget);
      expect(find.text('Balanced'), findsOneWidget);
      expect(find.text('Dynamic'), findsOneWidget);

      // 8. Navigate to Wallet tab (Practice mode)
      await tester.tap(find.byIcon(Icons.account_balance_wallet_outlined));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('PRACTICE ACTIVITY LEDGER'), findsOneWidget);
      expect(
        find.text(
          'No practice ledger activity yet. Add practice funds above to get started.',
        ),
        findsOneWidget,
      );
      expect(find.text('Add Funds'), findsOneWidget);
      expect(find.text('Practice Funds'), findsOneWidget);
      expect(find.text('Withdraw USDT'), findsNothing);
      expect(find.text('\$10000.00'), findsOneWidget);

      // 9. Open Practice Funds sheet above bottom nav and add $2,500
      await tester.tap(find.text('Practice Funds'));
      await tester.pumpAndSettle();
      expect(find.text('Add Practice Funds'), findsNWidgets(2));
      await tester.tap(find.text('Add Practice Funds').last);
      await tester.pumpAndSettle();
      expect(find.text('\$12500.00'), findsOneWidget);
      expect(find.text('Deposit · Practice Funds'), findsOneWidget);

      // 9b. Switch Wallet to Real mode and verify differentiated Real UI & ledger
      await tester.tap(find.text('Real'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('USDT (TRC-20) LEDGER'), findsOneWidget);
      expect(find.text('Deposit · Practice Funds'), findsNothing);
      expect(find.text('REAL USDT BALANCE'), findsOneWidget);
      expect(find.text('\$2450.00'), findsOneWidget);
      expect(find.text('Withdraw USDT'), findsOneWidget);
      expect(find.text('Practice Funds'), findsNothing);

      // Verify Withdraw sheet validation (TRC-20 address & live balance pill)
      await tester.tap(find.text('Withdraw USDT'));
      await tester.pumpAndSettle();
      expect(find.text('Avail \$2450.00'), findsOneWidget);
      await tester.tap(find.text('Submit Withdrawal Request'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Enter a valid USDT (TRC-20) wallet address starting with T.',
        ),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      // 10. Open Account section from Wallet header pill
      await tester.tap(find.byIcon(Icons.person_outline_rounded).first);
      await tester.pumpAndSettle();
      expect(find.text('PROFILE DETAILS'), findsOneWidget);
      expect(find.text('EMAIL ADDRESS'), findsOneWidget);
      expect(find.text('PASSWORD & SECURITY'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -650));
      await tester.pumpAndSettle();
      expect(find.text('NOTIFICATIONS'), findsOneWidget);
      expect(find.text('Push notifications'), findsOneWidget);
      expect(find.text('Biometric app lock'), findsOneWidget);

      // 11. Open Contact support and verify validation + submission
      await tester.drag(find.byType(ListView), const Offset(0, -450));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Contact support'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contact support'));
      await tester.pumpAndSettle();
      expect(find.text('SEND A MESSAGE'), findsOneWidget);
      await tester.tap(find.text('Send message'));
      await tester.pumpAndSettle();
      expect(
        find.text('Please write at least 10 characters so we can help.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Message'),
        'Please check my USDT deposit confirmation.',
      );
      await tester.tap(find.text('Send message'));
      await tester.pumpAndSettle();
      expect(find.text('NOTIFICATIONS'), findsOneWidget);

      repo.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'Margin, pip value helpers and position actions behave accurately',
    () async {
      final repo = MockSmartForexRepository();
      addTearDown(repo.dispose);
      final markets = repo.currentMarketsSnapshot();
      final eurusd = markets.firstWhere((m) => m.symbol == 'EURUSD');

      // 1.00 lot EURUSD -> $10/pip approx; 0.10 lot at 5x leverage -> ~$2,195 margin
      expect(estimateUsdPerPip(eurusd, 1.0, markets), closeTo(10.0, 0.2));
      final margin = estimateRequiredMarginUsd(
        eurusd,
        0.10,
        eurusd.ask,
        5,
        markets,
      );
      expect(margin, greaterThan(1500));

      // Place Limit order, modify, and cancel cleanly
      final pending = await repo.placeOrder(
        mode: AccountMode.practice,
        symbol: 'EURUSD',
        side: OrderSide.buy,
        orderType: OrderType.limit,
        lots: 0.20,
        limitOrStopPrice: 1.0800,
      );
      expect(pending.isPending, isTrue);
      await repo.modifyPendingOrder(
        mode: AccountMode.practice,
        orderId: pending.id,
        lots: 0.30,
        price: 1.0810,
      );
      var positions = await repo.fetchPositions(AccountMode.practice);
      expect(
        positions.firstWhere((p) => p.id == pending.id).lots,
        closeTo(0.30, 0.001),
      );
      await repo.cancelPendingOrder(AccountMode.practice, pending.id);
      positions = await repo.fetchPositions(AccountMode.practice);
      expect(positions.where((p) => p.id == pending.id), isEmpty);

      // Reverse + Close All
      final openPos = positions.firstWhere((p) => p.isOpen && !p.isPending);
      final revMsg = await repo.reversePosition(AccountMode.practice, openPos.id);
      expect(revMsg, contains('Reversed'));
      final closedCount = await repo.closeAllPositions(AccountMode.practice);
      expect(closedCount, greaterThanOrEqualTo(1));
    },
  );

  testWidgets(
    'Unverified signup redirects to /verify then enters Dashboard after verification',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _UnverifiedRegisterRepo();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            smartForexRepositoryProvider.overrideWithValue(repo),
            onboardingProvider.overrideWith(
              () => OnboardingNotifier(persist: false),
            ),
            biometricLockProvider.overrideWith(
              () => BiometricLockNotifier(persist: false),
            ),
            appUpdateProvider.overrideWith(
              () => AppUpdateNotifier(enableAutoCheck: false),
            ),
          ],
          child: const SmartForexApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 1700));
      await tester.pump(const Duration(milliseconds: 400));

      // Skip onboarding -> Login -> Open account
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Don't have an account? Open account"));
      await tester.pumpAndSettle();
      expect(find.text('OPEN ACCOUNT'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Test Trader',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'new@smartforex.online',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'StrongPass123',
      );
      await tester.tap(find.text('Open free account'));
      await tester.pumpAndSettle();

      // Redirected cleanly to /verify
      expect(find.text('VERIFY YOUR EMAIL'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Verification Code'),
        '12',
      );
      await tester.tap(find.text('Verify Email'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter the verification code sent to your email.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Verification Code'),
        '123456',
      );
      await tester.tap(find.text('Verify Email'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Dashboard'), findsOneWidget);

      repo.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  test('AppUpdateInfo evaluates hasUpdate and isRequired cleanly', () {
    final optional = AppUpdateInfo.fromJson(
      const {
        'latest_version': '1.0.1',
        'latest_build': 2,
        'min_supported_build': 1,
        'force_update': false,
        'apk_url':
            'https://github.com/Khushboo-79/Smart-forex-app/releases/latest/download/app-release.apk',
        'notes': 'Bug fixes',
      },
      currentVersion: '1.0.0',
      currentBuild: 1,
    );
    expect(optional.hasUpdate, isTrue);
    expect(optional.isRequired, isFalse);

    final forced = AppUpdateInfo.fromJson(
      const {
        'latest_version': '2.0.0',
        'latest_build': 4,
        'min_supported_build': 3,
        'force_update': false,
        'apk_url':
            'https://github.com/Khushboo-79/Smart-forex-app/releases/latest/download/app-release.apk',
      },
      currentVersion: '1.0.1',
      currentBuild: 2,
    );
    expect(forced.hasUpdate, isTrue);
    expect(forced.isRequired, isTrue);
  });

  testWidgets(
    'In-app update notification banner & sheet show when newer GitHub release exists',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = MockSmartForexRepository();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            smartForexRepositoryProvider.overrideWithValue(repo),
            onboardingProvider.overrideWith(
              () => OnboardingNotifier(persist: false),
            ),
            biometricLockProvider.overrideWith(
              () => BiometricLockNotifier(persist: false),
            ),
            appUpdateProvider.overrideWith(
              () => AppUpdateNotifier(service: _FakeUpdateService()),
            ),
          ],
          child: const SmartForexApp(),
        ),
      );

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 1700));
      await tester.pump(const Duration(milliseconds: 400));

      // Skip onboarding -> update banner should already show on Sign In screen
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(
        find.text('Update v1.2.0 available · Tap to download & install'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'trader@smartforex.online',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'password123',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 300));

      // Verify green OTA update notification banner rendered at top of shell
      expect(
        find.text('Update v1.2.0 available · Tap to download & install'),
        findsOneWidget,
      );

      // Tap banner -> opens App Update sheet with changelog & SHA-256 note
      await tester.tap(
        find.text('Update v1.2.0 available · Tap to download & install'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('NEW VERSION v1.2.0+5'), findsOneWidget);
      expect(
        find.text('New live alerts and chart zoom upgrade.'),
        findsOneWidget,
      );
      expect(find.text('Download & Install Update'), findsOneWidget);

      // Dismiss via Later -> banner hides
      await tester.tap(find.text('Later'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text('Update v1.2.0 available · Tap to download & install'),
        findsNothing,
      );

      repo.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'AI Trading sliders update locally while dragging and commit once on release',
    (WidgetTester tester) async {
      final trackingRepo = _TrackingAiRepo();
      addTearDown(trackingRepo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            smartForexRepositoryProvider.overrideWithValue(trackingRepo),
          ],
          child: const MaterialApp(home: Scaffold(body: AiTradingScreen())),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      final leverageSlider = find.byType(Slider).at(0);
      final gesture = await tester.startGesture(
        tester.getCenter(leverageSlider),
      );
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-25, 0));
      await tester.pump();

      // Still dragging -> zero network writes should have happened yet
      expect(trackingRepo.updateCalls, 0);

      await gesture.up();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));

      // Exactly 1 commit after releasing the slider thumb
      expect(trackingRepo.updateCalls, 1);

      // Drag Trading Budget slider
      final budgetSlider = find.byType(Slider).at(1);
      await tester.ensureVisible(budgetSlider);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.drag(budgetSlider, const Offset(50, 0));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(trackingRepo.updateCalls, 2);

      // Scroll down to reveal Crash Shield & Value Alert slider, then drag it
      await tester.scrollUntilVisible(
        find.text('CRASH SHIELD & PROTECTIONS'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(milliseconds: 200));
      final alertSlider = find.byType(Slider).last;
      await tester.ensureVisible(alertSlider);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.drag(alertSlider, const Offset(-80, 0));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 200));
      expect(trackingRepo.updateCalls, 3);

      trackingRepo.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'AiSettingsNotifier ignores stale out-of-order save responses',
    () async {
      final slowRepo = _OutOfOrderAiRepo();
      addTearDown(slowRepo.dispose);

      final container = ProviderContainer(
        overrides: [
          smartForexRepositoryProvider.overrideWithValue(slowRepo),
        ],
      );
      addTearDown(container.dispose);

      final initial = await container.read(aiSettingsProvider.future);
      expect(initial.leverage, 5);

      // First slow save (leverage = 18) vs newer fast save (leverage = 7)
      final c1 = Completer<AiSettings>();
      final c2 = Completer<AiSettings>();
      slowRepo.completers.addAll([c1, c2]);

      final f1 = container
          .read(aiSettingsProvider.notifier)
          .updateSettings(initial.copyWith(leverage: 18));
      final f2 = container
          .read(aiSettingsProvider.notifier)
          .updateSettings(initial.copyWith(leverage: 7));

      // Newer save finishes first
      c2.complete(initial.copyWith(leverage: 7));
      await f2;
      expect(container.read(aiSettingsProvider).requireValue.leverage, 7);

      // Older delayed save finishes later — MUST NOT jump leverage back to 18
      c1.complete(initial.copyWith(leverage: 18));
      await f1;
      expect(container.read(aiSettingsProvider).requireValue.leverage, 7);
    },
  );

  test(
    'PushNotificationService sanitizes routes, handles trade_batch & 401 expiry cleanly',
    () async {
      expect(PushNotificationService.channelId, 'smartforex_alerts');
      expect(PushNotificationService.tradesChannelId, 'smartforex_trades');
      expect(PushNotificationService.sanitizeRoute('/wallet'), '/wallet');
      expect(PushNotificationService.sanitizeRoute('/trade'), '/trade');
      expect(PushNotificationService.sanitizeRoute('/ai'), '/ai');
      expect(
        PushNotificationService.sanitizeRoute(null, event: 'trade_batch'),
        '/trade',
      );
      expect(
        PushNotificationService.sanitizeRoute(null, event: 'ai_trade_opened'),
        '/trade',
      );
      expect(
        PushNotificationService.sanitizeRoute(null, event: 'deposit_credited'),
        '/wallet',
      );
      expect(
        PushNotificationService.sanitizeRoute(null, event: 'crash_shield'),
        '/ai',
      );
      expect(PushNotificationService.sanitizeRoute('http://evil.com'), '/home');
      expect(PushNotificationService.sanitizeRoute(null), '/home');

      final repo = MockSmartForexRepository();
      addTearDown(repo.dispose);
      await repo.registerDeviceToken(token: 'fcm-test-token', platform: 'android');
      await repo.unregisterDeviceToken('fcm-test-token');

      final container = ProviderContainer(
        overrides: [
          smartForexRepositoryProvider.overrideWithValue(repo),
          pushNotificationsEnabledProvider.overrideWith(
            () => PushNotificationsNotifier(persist: false),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.notifier).enterPracticePreview();
      expect(container.read(authProvider), isNotNull);
      await container
          .read(pushNotificationsEnabledProvider.notifier)
          .setEnabled(false);
      expect(container.read(pushNotificationsEnabledProvider), isFalse);
      await container
          .read(pushNotificationsEnabledProvider.notifier)
          .setEnabled(true);
      expect(container.read(pushNotificationsEnabledProvider), isTrue);

      final pushSvc = container.read(pushNotificationServiceProvider);
      pushSvc.setPendingRoute('/trade');
      expect(pushSvc.consumePendingRoute(), '/trade');
      expect(pushSvc.consumePendingRoute(), isNull);

      container.read(authProvider.notifier).handleSessionExpired();
      expect(container.read(authProvider), isNull);
    },
  );

  test(
    'RemoteSmartForexRepository.restoreSession keeps session on transient error and clears on 401',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({});

      var mode = 'login';
      var unauthorizedCalls = 0;
      final client = MockClient((req) async {
        if (req.url.path == '/api/login') {
          return http.Response(
            jsonEncode({
              'ok': true,
              'email': 'khushboo@example.com',
              'name': 'Khushboo',
              'verify': false,
            }),
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie': 'sp_session=tok123; Path=/; HttpOnly',
            },
          );
        }
        if (req.url.path == '/api/me') {
          if (mode == 'transient_error') {
            throw const SocketException('Network waking up');
          }
          if (mode == 'unauthorized') {
            return http.Response(
              jsonEncode({'authenticated': false, 'error': 'Expired'}),
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'authenticated': true,
              'email': 'khushboo@example.com',
              'name': 'Khushboo',
              'verified': true,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      });

      final repo1 = RemoteSmartForexRepository(
        client: client,
        onUnauthorized: () => unauthorizedCalls++,
      );
      final signedIn = await repo1.signIn(
        email: 'khushboo@example.com',
        password: 'secret',
      );
      expect(signedIn.email, 'khushboo@example.com');
      repo1.dispose();

      // Simulate cold boot from notification tap during a transient network hiccup
      mode = 'transient_error';
      final repo2 = RemoteSmartForexRepository(
        client: client,
        onUnauthorized: () => unauthorizedCalls++,
      );
      final restored = await repo2.restoreSession();
      expect(restored, isNotNull);
      expect(restored!.email, 'khushboo@example.com');
      expect(restored.emailVerified, isTrue);
      expect(unauthorizedCalls, 0);

      // Explicit 401 MUST clear session and notify listener
      mode = 'unauthorized';
      final expired = await repo2.restoreSession();
      expect(expired, isNull);
      expect(unauthorizedCalls, 1);
      repo2.dispose();
    },
  );

  test(
    'RemoteSmartForexRepository.requestWithdrawal handles 409 need_code, 400 retry, and 200 ok',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      FlutterSecureStorage.setMockInitialValues({});

      final seenBodies = <Map<String, dynamic>>[];
      final client = MockClient((req) async {
        if (req.url.path == '/api/exit-request') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          seenBodies.add(body);
          final code = body['code']?.toString() ?? '';
          if (code.isEmpty) {
            return http.Response(
              jsonEncode({
                'need_code': true,
                'email': 'khushboo@example.com',
                'error': 'We emailed a 6-digit code.',
              }),
              409,
              headers: {'content-type': 'application/json'},
            );
          }
          if (code != '123456') {
            return http.Response(
              jsonEncode({'need_code': true, 'error': 'Incorrect code.'}),
              400,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({'ok': true, 'id': 42, 'amount': 200.0}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      });

      final repo = RemoteSmartForexRepository(client: client);
      addTearDown(repo.dispose);

      // Step 1: initial POST without code -> 409 with needCode=true
      await expectLater(
        () => repo.requestWithdrawal(
          amountUsd: 200,
          trc20Address: 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE',
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.needCode, 'needCode', isTrue),
        ),
      );

      // Step 2: wrong code -> 400 with needCode=true
      await expectLater(
        () => repo.requestWithdrawal(
          amountUsd: 200,
          trc20Address: 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE',
          code: '000000',
        ),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 400)
              .having((e) => e.needCode, 'needCode', isTrue),
        ),
      );

      // Step 3: right code -> 200 ok with flat JSON body
      final tx = await repo.requestWithdrawal(
        amountUsd: 200,
        trc20Address: 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE',
        code: '123456',
      );
      expect(tx.id, '42');
      expect(tx.amountUsd, 200.0);
      expect(seenBodies.last['code'], '123456');
      expect(seenBodies.last.values.every((v) => v is! Map && v is! List), isTrue);
    },
  );

  testWidgets(
    'SmartForexApp restores session and opens /trade when launched with notification platform route',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 932));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      tester.platformDispatcher.defaultRouteNameTestValue = '/trade';
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);

      final repo = _RestoredSessionRepo();
      addTearDown(repo.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            smartForexRepositoryProvider.overrideWithValue(repo),
            onboardingProvider.overrideWith(
              () => OnboardingNotifier(persist: false),
            ),
            biometricLockProvider.overrideWith(
              () => BiometricLockNotifier(persist: false),
            ),
            appUpdateProvider.overrideWith(
              () => AppUpdateNotifier(enableAutoCheck: false),
            ),
          ],
          child: const SmartForexApp(),
        ),
      );

      // Let SplashScreen (1600ms delay + restoreSession) complete cleanly.
      await tester.pump(const Duration(milliseconds: 1800));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Sign in to your account.'), findsNothing);
      expect(find.text('Trade'), findsWidgets);

      repo.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );
}

class _RestoredSessionRepo extends MockSmartForexRepository {
  @override
  Future<UserProfile?> restoreSession() async => const UserProfile(
    id: 'khushboo@example.com',
    name: 'Khushboo',
    email: 'khushboo@example.com',
    emailVerified: true,
  );
}

class _TrackingAiRepo extends MockSmartForexRepository {
  int updateCalls = 0;

  @override
  Future<AiSettings> updateAiSettings(AiSettings next) async {
    updateCalls++;
    return super.updateAiSettings(next);
  }
}

class _OutOfOrderAiRepo extends MockSmartForexRepository {
  final List<Completer<AiSettings>> completers = [];
  int _idx = 0;

  @override
  Future<AiSettings> updateAiSettings(AiSettings next) {
    return completers[_idx++].future;
  }
}
