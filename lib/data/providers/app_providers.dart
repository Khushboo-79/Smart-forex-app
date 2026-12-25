import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../models/ai_models.dart';
import '../models/market_models.dart';
import '../models/trading_models.dart';
import '../repositories/remote_smart_forex_repository.dart';
import '../repositories/smart_forex_repository.dart';
import '../services/app_update_service.dart';
import '../services/push_notification_service.dart';

/// Toggle: `true` → live backend at smartforex.online, `false` → mock data.
const bool kUseLiveBackend = true;

/// Single DI point for the repository. Swaps between Remote and Mock.
final smartForexRepositoryProvider = Provider<SmartForexRepository>((ref) {
  final SmartForexRepository repo;
  if (kUseLiveBackend) {
    repo = RemoteSmartForexRepository(
      onUnauthorized: () =>
          ref.read(authProvider.notifier).handleSessionExpired(),
    );
  } else {
    repo = MockSmartForexRepository();
  }
  ref.onDispose(repo.dispose);
  return repo;
});

/// Tracks whether the user has completed or skipped the onboarding walkthrough.
class OnboardingNotifier extends Notifier<bool> {
  OnboardingNotifier({this.persist = true});

  final bool persist;
  static const _storage = FlutterSecureStorage();
  static const _seenKey = 'onboarding_seen';
  bool _loaded = false;

  @override
  bool build() => false;

  Future<bool> load() async {
    if (_loaded) return state;
    if (persist) {
      try {
        final raw = await _storage.read(key: _seenKey);
        state = raw == 'true';
      } catch (_) {
        state = false;
      }
    }
    _loaded = true;
    return state;
  }

  Future<void> markCompleted() async {
    state = true;
    _loaded = true;
    if (persist) {
      try {
        await _storage.write(key: _seenKey, value: 'true');
      } catch (_) {}
    }
  }

  Future<void> reset() async {
    state = false;
    _loaded = true;
    if (persist) {
      try {
        await _storage.delete(key: _seenKey);
      } catch (_) {}
    }
  }
}

final onboardingProvider = NotifierProvider<OnboardingNotifier, bool>(
  OnboardingNotifier.new,
);

/// Authentication session state.
class AuthNotifier extends Notifier<UserProfile?> {
  @override
  UserProfile? build() => null;

  Future<UserProfile?> restoreSession() async {
    try {
      final user = await ref
          .read(smartForexRepositoryProvider)
          .restoreSession();
      if (user != null) {
        state = user;
      }
      return user;
    } catch (_) {
      return null;
    }
  }

  Future<void> signIn(String email, String password) async {
    final repo = ref.read(smartForexRepositoryProvider);
    final user = await repo.signIn(email: email, password: password);
    state = user;
    try {
      state = await repo.fetchAccountProfile();
    } catch (_) {}
  }

  Future<void> refreshProfile() async {
    final profile =
        await ref.read(smartForexRepositoryProvider).fetchAccountProfile();
    state = profile;
  }

  Future<void> updateProfile({required String name, String? phone}) async {
    final updated = await ref
        .read(smartForexRepositoryProvider)
        .updateProfile(name: name, phone: phone);
    state = updated;
  }

  Future<void> setEmail(String newEmail) async {
    final cur = state;
    if (cur != null && newEmail.isNotEmpty) {
      state = cur.copyWith(email: newEmail);
    }
  }

  Future<void> setTradeEmails(bool enabled) async {
    final saved = await ref
        .read(smartForexRepositoryProvider)
        .setTradeEmails(enabled: enabled);
    final cur = state;
    if (cur != null) {
      state = cur.copyWith(tradeEmails: saved);
    }
  }

  Future<void> register({
    required String name,
    required String email,
    String? mobile,
    required String password,
  }) async {
    final user = await ref
        .read(smartForexRepositoryProvider)
        .register(name: name, email: email, mobile: mobile, password: password);
    state = user;
  }

  Future<void> enterPracticePreview() async {
    state = const UserProfile(
      id: 'usr-practice',
      name: 'Trader',
      email: 'practice@smartforex.online',
      emailVerified: true,
    );
  }

  Future<void> verifySignupCode(String code) async {
    await ref.read(smartForexRepositoryProvider).verifySignupCode(code);
    final cur = state;
    if (cur != null) {
      state = cur.copyWith(emailVerified: true);
    }
  }

  Future<void> resendSignupCode() async {
    await ref.read(smartForexRepositoryProvider).resendSignupCode();
  }

  Future<void> signOut() async {
    final repo = ref.read(smartForexRepositoryProvider);
    final token = ref.read(pushNotificationServiceProvider).currentToken;
    if (token != null && token.isNotEmpty) {
      await repo.unregisterDeviceToken(token);
    }
    await repo.signOut();
    ref.read(biometricLockProvider.notifier).markUnlocked();
    state = null;
  }

  void handleSessionExpired() {
    if (state == null) return;
    ref.read(biometricLockProvider.notifier).markUnlocked();
    state = null;
  }
}

/// Optional Biometric App Lock (Face ID / Fingerprint) persisted locally.
class BiometricLockState {
  const BiometricLockState({
    this.enabled = false,
    this.unlocked = true,
    this.loaded = false,
  });

  final bool enabled;
  final bool unlocked;
  final bool loaded;

  bool get isLocked => enabled && !unlocked;

  BiometricLockState copyWith({bool? enabled, bool? unlocked, bool? loaded}) =>
      BiometricLockState(
        enabled: enabled ?? this.enabled,
        unlocked: unlocked ?? this.unlocked,
        loaded: loaded ?? this.loaded,
      );
}

class BiometricLockNotifier extends Notifier<BiometricLockState> {
  BiometricLockNotifier({this.persist = true});

  final bool persist;
  static const _storage = FlutterSecureStorage();
  static const _bioKey = 'biometric_lock_enabled';
  final LocalAuthentication _localAuth = LocalAuthentication();

  @override
  BiometricLockState build() => const BiometricLockState();

  Future<void> load({required bool hasSession}) async {
    if (state.loaded) return;
    bool enabled = false;
    if (persist) {
      try {
        enabled = (await _storage.read(key: _bioKey)) == 'true';
      } catch (_) {}
    }
    state = BiometricLockState(
      enabled: enabled,
      unlocked: !(enabled && hasSession),
      loaded: true,
    );
  }

  Future<bool> isDeviceSupported() async {
    try {
      return await _localAuth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> unlockWithBiometrics() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      if (!supported) {
        return false;
      }
      final ok = await _localAuth.authenticate(
        localizedReason: 'Unlock your SmartForex trading account',
      );
      if (ok) {
        state = state.copyWith(unlocked: true);
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setEnabled(bool next) async {
    if (!next) {
      state = state.copyWith(enabled: false, unlocked: true, loaded: true);
      if (persist) {
        try {
          await _storage.write(key: _bioKey, value: 'false');
        } catch (_) {}
      }
      return false;
    }
    final supported = await isDeviceSupported();
    if (!supported) {
      throw Exception('Biometric or device unlock is not available on this device.');
    }
    final ok = await _localAuth.authenticate(
      localizedReason: 'Confirm identity to enable Biometric App Lock',
    );
    if (!ok) {
      return state.enabled;
    }
    state = state.copyWith(enabled: true, unlocked: true, loaded: true);
    if (persist) {
      try {
        await _storage.write(key: _bioKey, value: 'true');
      } catch (_) {}
    }
    return true;
  }

  void markUnlocked() {
    if (!state.unlocked) {
      state = state.copyWith(unlocked: true);
    }
  }
}

final biometricLockProvider =
    NotifierProvider<BiometricLockNotifier, BiometricLockState>(
      BiometricLockNotifier.new,
    );

final authProvider = NotifierProvider<AuthNotifier, UserProfile?>(
  AuthNotifier.new,
);

/// Active Account Mode (Practice vs Real).
class AccountModeNotifier extends Notifier<AccountMode> {
  @override
  AccountMode build() => AccountMode.practice;

  void setMode(AccountMode mode) => state = mode;
}

final accountModeProvider = NotifierProvider<AccountModeNotifier, AccountMode>(
  AccountModeNotifier.new,
);

/// Selected market symbol for the Trading Terminal & Chart.
class SelectedSymbolNotifier extends Notifier<String> {
  @override
  String build() => 'AUDUSD';

  void select(String symbol) => state = symbol;
}

final selectedSymbolProvider = NotifierProvider<SelectedSymbolNotifier, String>(
  SelectedSymbolNotifier.new,
);

/// Selected chart timeframe.
class SelectedTimeframeNotifier extends Notifier<ChartTimeframe> {
  @override
  ChartTimeframe build() => ChartTimeframe.h1;

  void select(ChartTimeframe tf) => state = tf;
}

final selectedTimeframeProvider =
    NotifierProvider<SelectedTimeframeNotifier, ChartTimeframe>(
      SelectedTimeframeNotifier.new,
    );

/// Selected Markets category filter.
class SelectedCategoryNotifier extends Notifier<MarketCategory> {
  @override
  MarketCategory build() => MarketCategory.all;

  void select(MarketCategory cat) => state = cat;
}

final selectedCategoryProvider =
    NotifierProvider<SelectedCategoryNotifier, MarketCategory>(
      SelectedCategoryNotifier.new,
    );

/// Search query in Markets watchlist.
class MarketSearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String q) => state = q;
}

final marketSearchProvider = NotifierProvider<MarketSearchNotifier, String>(
  MarketSearchNotifier.new,
);

/// Live streaming 56 markets (SSE/tick equivalent).
final marketsStreamProvider = StreamProvider<List<MarketInstrument>>((
  ref,
) async* {
  final repo = ref.watch(smartForexRepositoryProvider);
  yield repo.currentMarketsSnapshot();
  yield* repo.watchMarkets();
});

/// Public live AI engine briefing (`GET /api/engine/live` shape).
final engineBriefingProvider = FutureProvider<AiEngineBriefing>((ref) {
  return ref.watch(smartForexRepositoryProvider).fetchEngineBriefing();
});

/// Candles for currently selected symbol + timeframe.
final chartCandlesProvider = FutureProvider<List<CandleBar>>((ref) {
  final symbol = ref.watch(selectedSymbolProvider);
  final tf = ref.watch(selectedTimeframeProvider);
  return ref.watch(smartForexRepositoryProvider).fetchCandles(symbol, tf);
});

/// Revision trigger to refresh account/positions/wallet after actions.
class PortfolioRevisionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final portfolioRevisionProvider =
    NotifierProvider<PortfolioRevisionNotifier, int>(
      PortfolioRevisionNotifier.new,
    );

final accountSummaryProvider = FutureProvider<AccountSummary>((ref) {
  final user = ref.watch(authProvider);
  ref.watch(portfolioRevisionProvider);
  final mode = ref.watch(accountModeProvider);
  if (user == null) {
    return AccountSummary(
      mode: mode,
      balance: 0,
      usedMargin: 0,
      closedPl: 0,
      openPl: 0,
      activeAiTrades: 0,
    );
  }
  return ref.watch(smartForexRepositoryProvider).fetchAccountSummary(mode);
});

final positionsProvider = FutureProvider<List<TradePosition>>((ref) {
  final user = ref.watch(authProvider);
  ref.watch(portfolioRevisionProvider);
  final mode = ref.watch(accountModeProvider);
  if (user == null) return const [];
  return ref.watch(smartForexRepositoryProvider).fetchPositions(mode);
});

/// Live account summary combining server-fetched balance/margin/closed P/L
/// with real-time floating P/L recalculated on every SSE market tick
/// (zero HTTP polling or loading flicker).
final liveAccountSummaryProvider = Provider<AsyncValue<AccountSummary>>((ref) {
  final baseAsync = ref.watch(accountSummaryProvider);
  final positions = ref.watch(positionsProvider).asData?.value ?? const [];
  final markets = ref.watch(marketsStreamProvider).asData?.value ?? const [];

  return baseAsync.whenData((base) {
    if (base.isViewingUnfundedReal || base.isViewingRetiredPractice) {
      return base;
    }
    final openPositions =
        positions.where((p) => p.isOpen && !p.isPending).toList();
    if (openPositions.isEmpty || markets.isEmpty) {
      return base;
    }
    double liveOpenPl = 0.0;
    for (final p in openPositions) {
      liveOpenPl += computePositionFloatingPl(p, markets);
    }
    return AccountSummary(
      mode: base.mode,
      balance: base.balance,
      usedMargin: base.usedMargin,
      closedPl: base.closedPl,
      openPl: liveOpenPl,
      activeAiTrades: base.activeAiTrades,
      aiTradingEnabled: base.aiTradingEnabled,
      serverIsLive: base.serverIsLive,
      realCash: base.realCash,
      withdrawable: base.withdrawable,
    );
  });
});

/// Dual-AI Trading settings notifier.
class AiSettingsNotifier extends AsyncNotifier<AiSettings> {
  int _updateSeq = 0;

  @override
  Future<AiSettings> build() {
    ref.watch(authProvider);
    return ref.watch(smartForexRepositoryProvider).fetchAiSettings();
  }

  Future<void> updateSettings(AiSettings next) async {
    final seq = ++_updateSeq;
    state = AsyncData(next);
    final saved = await ref
        .read(smartForexRepositoryProvider)
        .updateAiSettings(next);
    // Ignore stale responses if the user already adjusted a control again.
    if (seq == _updateSeq) {
      state = AsyncData(saved);
      ref.read(portfolioRevisionProvider.notifier).bump();
    }
  }

  Future<void> setTradingMode(bool aiEnabled) async {
    await ref
        .read(smartForexRepositoryProvider)
        .setTradingMode(aiEnabled: aiEnabled);
    final current = state.asData?.value;
    if (current != null) {
      state = AsyncData(current.copyWith(enabled: aiEnabled));
    } else {
      ref.invalidateSelf();
    }
    ref.read(portfolioRevisionProvider.notifier).bump();
  }
}

final aiSettingsProvider =
    AsyncNotifierProvider<AiSettingsNotifier, AiSettings>(
      AiSettingsNotifier.new,
    );

final aiDecisionLogsProvider = FutureProvider<List<AiDecisionLog>>((ref) {
  final user = ref.watch(authProvider);
  ref.watch(portfolioRevisionProvider);
  if (user == null) return const [];
  return ref.watch(smartForexRepositoryProvider).fetchAiDecisionLogs();
});

final walletTransactionsProvider = FutureProvider<List<WalletTransaction>>((
  ref,
) {
  final user = ref.watch(authProvider);
  ref.watch(portfolioRevisionProvider);
  if (user == null) return const [];
  return ref.watch(smartForexRepositoryProvider).fetchWalletTransactions();
});

final symbolSentimentProvider = FutureProvider<TraderSentiment>((ref) {
  final user = ref.watch(authProvider);
  final symbol = ref.watch(selectedSymbolProvider);
  if (user == null) {
    return TraderSentiment(symbol: symbol, available: false);
  }
  return ref.watch(smartForexRepositoryProvider).fetchSentiment(symbol);
});

final liveAiViewProvider = FutureProvider<LiveAiView>((ref) {
  final user = ref.watch(authProvider);
  ref.watch(portfolioRevisionProvider);
  ref.watch(accountModeProvider);
  if (user == null) {
    return const LiveAiView(
      acting: false,
      decided: false,
      stance: '',
      note: '',
    );
  }
  return ref.watch(smartForexRepositoryProvider).fetchAiView();
});

final priceAlertsProvider = FutureProvider<List<PriceAlert>>((ref) {
  final user = ref.watch(authProvider);
  ref.watch(portfolioRevisionProvider);
  if (user == null) return const [];
  return ref.watch(smartForexRepositoryProvider).fetchAlerts();
});

/// Self-hosted GitHub Releases OTA APK updater state & actions.
class AppUpdateNotifier extends Notifier<AppUpdateState> {
  AppUpdateNotifier({
    this.enableAutoCheck = true,
    AppUpdateService? service,
  }) : _service = service ?? AppUpdateService();

  final bool enableAutoCheck;
  final AppUpdateService _service;
  File? _downloadedApk;
  bool _checkInFlight = false;
  DateTime? _lastAutoCheckAt;

  @override
  AppUpdateState build() => const AppUpdateState();

  Future<void> checkForUpdates({bool manual = false}) async {
    if (_checkInFlight) return;
    if (!manual) {
      if (!enableAutoCheck) return;
      final now = DateTime.now();
      if (_lastAutoCheckAt != null &&
          now.difference(_lastAutoCheckAt!) < const Duration(minutes: 5)) {
        return;
      }
      _lastAutoCheckAt = now;
    }

    _checkInFlight = true;
    try {
      final (ver, buildNum) = await _service.readInstalledVersion();
      state = state.copyWith(
        phase: manual ? AppUpdatePhase.checking : state.phase,
        clearError: true,
        currentVersion: ver,
        currentBuild: buildNum,
      );

      final info = await _service.fetchUpdateInfo(
        currentVersion: ver,
        currentBuild: buildNum,
      );

      if (info == null) {
        state = state.copyWith(
          phase: AppUpdatePhase.error,
          error:
              'Unable to reach GitHub for updates. Check your internet connection and tap Try Again.',
        );
        return;
      }

      if (info.hasUpdate) {
        state = state.copyWith(
          phase: AppUpdatePhase.available,
          info: info,
          clearError: true,
        );
      } else {
        state = state.copyWith(
          phase: AppUpdatePhase.upToDate,
          info: info,
          clearError: true,
        );
      }
    } finally {
      _checkInFlight = false;
    }
  }

  Future<void> downloadAndInstall() async {
    final info = state.info;
    if (info == null || !info.hasUpdate) return;
    try {
      File? file = _downloadedApk;
      if (file == null || !await file.exists()) {
        state = state.copyWith(
          phase: AppUpdatePhase.downloading,
          progress: 0.0,
          clearError: true,
        );
        file = await _service.downloadAndVerifyApk(
          info,
          onProgress: (p) {
            state = state.copyWith(
              phase: AppUpdatePhase.downloading,
              progress: p,
            );
          },
          onVerifying: () {
            state = state.copyWith(phase: AppUpdatePhase.verifying);
          },
        );
        _downloadedApk = file;
      }

      state = state.copyWith(
        phase: AppUpdatePhase.readyToInstall,
        clearError: true,
      );
      await _service.launchInstaller(file);
    } catch (e) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        error: e.toString(),
      );
    }
  }

  void dismissCurrentBanner() {
    final info = state.info;
    if (info != null && !info.isRequired) {
      state = state.copyWith(dismissedBuild: info.latestBuild);
    }
  }
}

final appUpdateProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateState>(
      AppUpdateNotifier.new,
    );

final pushNotificationServiceProvider = Provider<PushNotificationService>((
  ref,
) {
  final service = PushNotificationService();
  ref.onDispose(service.dispose);
  return service;
});

/// Controls whether mobile FCM push alerts are enabled for this signed-in phone.
class PushNotificationsNotifier extends Notifier<bool> {
  PushNotificationsNotifier({this.persist = true});

  final bool persist;
  static const _storage = FlutterSecureStorage();
  static const _prefKey = 'push_notifications_enabled';
  bool _loaded = false;

  @override
  bool build() => true;

  Future<bool> load() async {
    if (_loaded) return state;
    if (persist) {
      try {
        final raw = await _storage.read(key: _prefKey);
        state = raw != 'false';
      } catch (_) {
        state = true;
      }
    }
    _loaded = true;
    return state;
  }

  Future<void> setEnabled(bool next) async {
    state = next;
    _loaded = true;
    if (persist) {
      try {
        await _storage.write(
          key: _prefKey,
          value: next ? 'true' : 'false',
        );
      } catch (_) {}
    }

    final push = ref.read(pushNotificationServiceProvider);
    final repo = ref.read(smartForexRepositoryProvider);
    final user = ref.read(authProvider);
    final token = push.currentToken;

    if (!next) {
      if (token != null && token.isNotEmpty) {
        await repo.unregisterDeviceToken(token);
        push.setSyncStatus('Disabled by user');
      }
      return;
    }

    if (user != null) {
      final resolvedToken =
          (token != null && token.isNotEmpty) ? token : await push.refreshFcmToken();
      if (resolvedToken != null && resolvedToken.isNotEmpty) {
        final status = await repo.registerDeviceToken(
          token: resolvedToken,
          platform: push.platformName,
        );
        push.setSyncStatus(status);
      }
    }
  }
}

final pushNotificationsEnabledProvider =
    NotifierProvider<PushNotificationsNotifier, bool>(
      PushNotificationsNotifier.new,
    );
