import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/ai_models.dart';
import '../models/market_models.dart';
import '../models/trading_models.dart';
import 'smart_forex_repository.dart';

/// Real repository connecting to `https://smartforex.online` REST + SSE backend.
class RemoteSmartForexRepository implements SmartForexRepository {
  RemoteSmartForexRepository({
    String? baseUrl,
    this.onUnauthorized,
    http.Client? client,
  }) : _baseUrl = baseUrl ?? 'https://smartforex.online',
       _client = client ?? http.Client() {
    _marketCache = MockSmartForexRepository.build56Markets();
  }

  final String _baseUrl;
  final void Function()? onUnauthorized;
  final _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: true),
  );
  final http.Client _client;
  String? _sessionToken;
  String _sessionDiagnostic = 'Not checked';

  @override
  String get sessionDiagnostic => _sessionDiagnostic;
  List<MarketInstrument> _marketCache = [];
  final Set<String> _fallbackCandleKeys = {};

  final _marketsController =
      StreamController<List<MarketInstrument>>.broadcast();
  http.Client? _sseClient;
  bool _sseActive = false;
  Timer? _sseFallbackTimer;
  Timer? _marketEmitTimer;
  DateTime _lastMarketEmitAt = DateTime.fromMillisecondsSinceEpoch(0);
  Future<Map<String, dynamic>>? _tradeAccountInFlight;
  Map<String, dynamic>? _tradeAccountCache;
  DateTime? _tradeAccountCacheAt;

  static const _sessionKey = 'sp_session';
  static const _profileCacheKey = 'cached_user_profile';
  static const _favsKey = 'favourite_symbols';

  // ── Helpers ──────────────────────────────────────────────────────────

  Map<String, String> _headers({bool isPost = false}) {
    final h = <String, String>{
      'Accept': 'application/json',
      if (isPost) 'Content-Type': 'application/json',
      if (_sessionToken != null) 'Cookie': 'sp_session=$_sessionToken',
      if (isPost) 'Origin': _baseUrl,
    };
    return h;
  }

  Future<File?> _sessionBackupFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}/sf_session_state.json');
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _readBackupMap() async {
    try {
      final file = await _sessionBackupFile();
      if (file == null || !await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeBackupMap({String? token, Map<String, dynamic>? profile}) async {
    try {
      final file = await _sessionBackupFile();
      if (file == null) return;
      final existing = await _readBackupMap();
      if (token != null) existing['token'] = token;
      if (profile != null) existing['profile'] = profile;
      await file.writeAsString(jsonEncode(existing), flush: true);
    } catch (_) {}
  }

  Future<void> _extractCookie(http.Response res) async {
    final setCookie = res.headers['set-cookie'];
    if (setCookie != null) {
      final match = RegExp(r'sp_session=([^;,\s]+)').firstMatch(setCookie);
      if (match != null) {
        final token = match.group(1);
        _sessionToken = token;
        if (token != null && token.isNotEmpty) {
          _sessionDiagnostic = 'Signed in (saved)';
          try {
            await _storage.write(key: _sessionKey, value: token);
          } catch (_) {}
          await _writeBackupMap(token: token);
        }
      }
    }
  }

  Future<void> _clearSession() async {
    _sessionToken = null;
    _stopSse();
    try {
      await _storage.delete(key: _sessionKey);
      await _storage.delete(key: _profileCacheKey);
    } catch (_) {}
    try {
      final file = await _sessionBackupFile();
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> _saveCachedProfile(UserProfile profile) async {
    final map = <String, dynamic>{
      'id': profile.id,
      'name': profile.name,
      'email': profile.email,
      'mobile': profile.mobile,
      'emailVerified': profile.emailVerified,
      'memberSince': profile.memberSince?.toIso8601String(),
      'tradeEmails': profile.tradeEmails,
    };
    try {
      await _storage.write(key: _profileCacheKey, value: jsonEncode(map));
    } catch (_) {}
    await _writeBackupMap(profile: map);
  }

  UserProfile? _profileFromCacheMap(dynamic map) {
    if (map is! Map<String, dynamic>) return null;
    final email = map['email']?.toString() ?? '';
    if (email.isEmpty) return null;
    return UserProfile(
      id: map['id']?.toString() ?? email,
      name: map['name']?.toString() ?? email.split('@').first,
      email: email,
      mobile: map['mobile']?.toString(),
      emailVerified: map['emailVerified'] == true,
      memberSince: map['memberSince'] != null
          ? DateTime.tryParse(map['memberSince'].toString())
          : null,
      tradeEmails: map['tradeEmails'] != false,
    );
  }

  Future<UserProfile?> _readCachedProfile() async {
    try {
      final raw = await _storage.read(key: _profileCacheKey);
      if (raw != null && raw.isNotEmpty) {
        final parsed = _profileFromCacheMap(jsonDecode(raw));
        if (parsed != null) return parsed;
      }
    } catch (_) {}
    final backup = await _readBackupMap();
    return _profileFromCacheMap(backup['profile']);
  }

  Future<void> _handleSessionExpired() async {
    _sessionDiagnostic = 'Expired (401)';
    await _clearSession();
    onUnauthorized?.call();
  }

  Future<Map<String, dynamic>> _decodeJsonResponse(http.Response res) async {
    await _extractCookie(res);
    if (res.statusCode == 401) {
      await _handleSessionExpired();
      throw const ApiException('Session expired — please sign in again.', 401);
    }
    if (res.statusCode >= 400) {
      final body = _tryDecodeJson(res.body);
      throw ApiException(
        body?['error']?.toString() ?? 'Request failed (${res.statusCode})',
        res.statusCode,
        needCode: body?['need_code'] == true,
        email: body?['email']?.toString(),
      );
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _get(String path, {Duration? timeout}) async {
    final req = _client.get(Uri.parse('$_baseUrl$path'), headers: _headers());
    final res = timeout != null ? await req.timeout(timeout) : await req;
    return _decodeJsonResponse(res);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    _tradeAccountCache = null;
    _tradeAccountCacheAt = null;
    final res = await _client.post(
      Uri.parse('$_baseUrl$path'),
      headers: _headers(isPost: true),
      body: jsonEncode(body),
    );
    return _decodeJsonResponse(res);
  }

  Future<Map<String, dynamic>> _getTradeAccountDeduped() async {
    final cached = _tradeAccountCache;
    final cachedAt = _tradeAccountCacheAt;
    if (cached != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) <
            const Duration(milliseconds: 600)) {
      return cached;
    }
    final existing = _tradeAccountInFlight;
    if (existing != null) return existing;

    final future = _get('/api/trade/account').then((data) {
      _tradeAccountCache = data;
      _tradeAccountCacheAt = DateTime.now();
      return data;
    }).whenComplete(() {
      _tradeAccountInFlight = null;
    });
    _tradeAccountInFlight = future;
    return future;
  }

  Map<String, dynamic>? _tryDecodeJson(String s) {
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Set<String> _favourites = {};

  Future<void> _loadFavourites() async {
    try {
      final saved = await _storage.read(key: _favsKey);
      if (saved != null && saved.isNotEmpty) {
        _favourites = saved.split(',').toSet();
      }
    } catch (_) {}
  }

  Future<void> _saveFavourites() async {
    try {
      await _storage.write(key: _favsKey, value: _favourites.join(','));
    } catch (_) {}
  }

  // ── Auth ─────────────────────────────────────────────────────────────

  UserProfile _userProfileFromMe(Map<String, dynamic> data) {
    return UserProfile(
      id: data['email']?.toString() ?? '',
      name: data['name']?.toString() ?? '',
      email: data['email']?.toString() ?? '',
      mobile: data['phone']?.toString(),
      emailVerified: data['verified'] == true,
      memberSince: data['member_since'] != null
          ? _parseTime(data['member_since'])
          : null,
      tradeEmails: data['trade_emails'] != false,
    );
  }

  @override
  Future<UserProfile?> restoreSession() async {
    var source = 'secure';
    try {
      _sessionToken = await _storage.read(key: _sessionKey);
    } catch (_) {
      _sessionToken = null;
    }
    if (_sessionToken == null || _sessionToken!.isEmpty) {
      final backup = await _readBackupMap();
      final backupToken = backup['token']?.toString();
      if (backupToken != null && backupToken.isNotEmpty) {
        _sessionToken = backupToken;
        source = 'backup';
        try {
          await _storage.write(key: _sessionKey, value: backupToken);
        } catch (_) {}
      }
    }
    await _loadFavourites();
    if (_sessionToken == null || _sessionToken!.isEmpty) {
      _sessionDiagnostic = 'No saved token';
      return null;
    }

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final data = await _get('/api/me', timeout: const Duration(seconds: 8));
        if (data['authenticated'] != true) {
          _sessionDiagnostic = 'Unauthenticated (/api/me)';
          await _clearSession();
          return null;
        }
        final profile = _userProfileFromMe(data);
        await _saveCachedProfile(profile);
        _sessionDiagnostic = 'Restored ($source)';
        _startSse();
        return profile;
      } on ApiException catch (e) {
        if (e.statusCode == 401 || e.statusCode == 403) {
          _sessionDiagnostic = 'Expired (${e.statusCode})';
          await _clearSession();
          return null;
        }
      } catch (_) {
        // Transient cold-start network/DNS hiccup: retry once without wiping session.
      }
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }

    final cached = await _readCachedProfile();
    _sessionDiagnostic = cached != null
        ? 'Restored (offline $source)'
        : 'Offline without cached profile';
    return cached;
  }

  @override
  Future<UserProfile> signIn({
    required String email,
    required String password,
  }) async {
    final data = await _post('/api/login', {
      'email': email,
      'password': password,
    });
    if (data['ok'] != true) {
      throw ApiException(data['error']?.toString() ?? 'Login failed', 400);
    }
    final profile = UserProfile(
      id: data['email']?.toString() ?? email,
      name: data['name']?.toString() ?? email.split('@').first,
      email: data['email']?.toString() ?? email,
      emailVerified: data['verify'] != true,
    );
    await _saveCachedProfile(profile);
    // Start SSE after successful login
    _startSse();
    return profile;
  }

  @override
  Future<UserProfile> register({
    required String name,
    required String email,
    String? mobile,
    required String password,
  }) async {
    final body = <String, dynamic>{
      'name': name,
      'email': email,
      'password': password,
    };
    if (mobile != null && mobile.isNotEmpty) body['phone'] = mobile;
    final data = await _post('/api/register', body);
    if (data['ok'] != true) {
      throw ApiException(
        data['error']?.toString() ?? 'Registration failed',
        400,
      );
    }
    final profile = UserProfile(
      id: data['email']?.toString() ?? email,
      name: data['name']?.toString() ?? name,
      email: data['email']?.toString() ?? email,
      emailVerified: data['verify'] != true,
    );
    await _saveCachedProfile(profile);
    _startSse();
    return profile;
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    await _post('/api/password/forgot', {'email': email});
  }

  @override
  Future<void> verifySignupCode(String code) async {
    await _post('/api/signup/verify', {'code': code.trim()});
  }

  @override
  Future<void> resendSignupCode() async {
    await _post('/api/signup/verify/resend', {});
  }

  @override
  Future<void> submitContactMessage({
    required String name,
    required String email,
    required String subject,
    required String message,
  }) async {
    await _post('/api/contact', {
      'name': name.trim(),
      'email': email.trim(),
      'subject': subject.trim(),
      'message': message.trim(),
    });
  }

  @override
  Future<void> signOut() async {
    try {
      await _post('/api/logout', {});
    } catch (_) {}
    await _clearSession();
  }

  @override
  Future<UserProfile> fetchAccountProfile() async {
    final data = await _get('/api/me');
    if (data['authenticated'] != true) {
      throw const ApiException('Please sign in.', 401);
    }
    final profile = _userProfileFromMe(data);
    await _saveCachedProfile(profile);
    return profile;
  }

  @override
  Future<UserProfile> updateProfile({
    required String name,
    String? phone,
  }) async {
    final data = await _post('/api/account/profile', {
      'name': name,
      'phone': phone ?? '',
    });
    final me = await fetchAccountProfile();
    return me.copyWith(
      name: data['name']?.toString() ?? name,
      mobile: data['phone']?.toString() ?? phone,
    );
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _post('/api/account/password', {
      'current': currentPassword,
      'new': newPassword,
    });
  }

  @override
  Future<String> requestEmailChange({
    required String newEmail,
    required String currentPassword,
  }) async {
    final data = await _post('/api/account/email', {
      'email': newEmail,
      'password': currentPassword,
    });
    return data['pending']?.toString() ?? newEmail;
  }

  @override
  Future<String> confirmEmailChange({required String code}) async {
    final data = await _post('/api/account/email/confirm', {'code': code});
    return data['email']?.toString() ?? '';
  }

  @override
  Future<bool> setTradeEmails({required bool enabled}) async {
    final data = await _post('/api/account/notifications', {
      'trade_emails': enabled,
    });
    return data['trade_emails'] == true;
  }

  // ── Engine Briefing (public) ─────────────────────────────────────────

  @override
  Future<AiEngineBriefing> fetchEngineBriefing() async {
    final data = await _get('/api/engine/live');
    return _parseEngineBriefing(data);
  }

  AiEngineBriefing _parseEngineBriefing(Map<String, dynamic> data) {
    final read = data['read'] as Map<String, dynamic>? ?? {};
    final brief = data['brief'] as Map<String, dynamic>? ?? {};
    final market = data['market'] as Map<String, dynamic>? ?? {};
    final marketState = data['market_state'] as Map<String, dynamic>? ?? {};
    final desk = data['desk'] as Map<String, dynamic>? ?? {};
    final coverage = data['coverage'] as Map<String, dynamic>? ?? {};
    final rates = data['rates'] as List? ?? [];
    final pairs = data['pairs'] as List? ?? [];

    // Parse mood tiles from `brief.moods` (live schema), falling back to `pairs`.
    final moodTiles = <AssetMoodTile>[];
    final rawMoods = brief['moods'] as List? ?? [];
    if (rawMoods.isNotEmpty) {
      for (final m in rawMoods) {
        if (m is Map<String, dynamic>) {
          final mood = (m['mood'] ?? 'MIXED').toString().toUpperCase();
          moodTiles.add(
            AssetMoodTile(
              asset: m['name']?.toString() ?? m['subject']?.toString() ?? '',
              mood: mood,
              isPositive:
                  mood == 'FIRMER' || mood == 'BULLISH' || mood == 'STEADY',
              isNeutral:
                  mood == 'MIXED' || mood == 'STEADY' || mood == 'NEUTRAL',
            ),
          );
        }
      }
    } else {
      for (final p in pairs) {
        if (p is Map<String, dynamic>) {
          final trend = (p['trend'] ?? p['mood'] ?? 'mixed')
              .toString()
              .toUpperCase();
          final mood = trend == 'UP'
              ? 'FIRMER'
              : trend == 'DOWN'
              ? 'SOFTER'
              : trend;
          moodTiles.add(
            AssetMoodTile(
              asset: p['asset']?.toString() ?? p['symbol']?.toString() ?? '',
              mood: mood,
              isPositive:
                  mood == 'FIRMER' || mood == 'BULLISH' || mood == 'STEADY',
              isNeutral:
                  mood == 'MIXED' || mood == 'STEADY' || mood == 'NEUTRAL',
            ),
          );
        }
      }
    }

    // Parse central bank rates (real schema uses `code`, `bank`, `rate`, `spread`).
    final bankRates = <CentralBankRate>[];
    bool hasUsd = false;
    for (final r in rates) {
      if (r is Map<String, dynamic>) {
        final code = (r['code'] ?? r['ccy'] ?? r['currency'] ?? '').toString();
        if (code.toUpperCase() == 'USD') hasUsd = true;
        bankRates.add(
          CentralBankRate(
            currency: code,
            bankName: r['bank']?.toString() ?? r['name']?.toString() ?? '',
            ratePct: ((r['rate'] ?? r['pct'] ?? 0) as num).toDouble(),
            diffVsUsd: ((r['spread'] ?? r['diff'] ?? r['vs_usd'] ?? 0) as num)
                .toDouble(),
          ),
        );
      }
    }
    final usdRate = data['usd_rate'];
    if (!hasUsd && usdRate is num) {
      bankRates.add(
        CentralBankRate(
          currency: 'USD',
          bankName: 'Federal Reserve',
          ratePct: usdRate.toDouble(),
          diffVsUsd: 0.0,
        ),
      );
    }
    bankRates.sort((a, b) => b.ratePct.compareTo(a.ratePct));

    // Parse drivers from `read.drivers` (fallback to top-level `drivers`).
    final drivers = <String>[];
    final rawDrivers = read['drivers'] ?? data['drivers'];
    if (rawDrivers is List) {
      for (final d in rawDrivers) {
        drivers.add(d.toString());
      }
    }

    final confidenceRaw =
        read['confidence'] ?? data['confidence'] ?? desk['confidence'] ?? 80;
    final confidence = confidenceRaw is num
        ? confidenceRaw.round()
        : int.tryParse('$confidenceRaw') ?? 80;

    final nextSecs = coverage['next_s'] ?? coverage['next'] ?? 6120;
    final nextDuration = Duration(
      seconds: nextSecs is num ? nextSecs.toInt() : 6120,
    );

    final counts = brief['counts'] as Map<String, dynamic>? ?? {};
    final newsRaw =
        counts['news'] ?? coverage['news'] ?? brief['news_read'] ?? 0;
    final eventsRaw =
        counts['events'] ?? coverage['events'] ?? brief['events_read'] ?? 0;

    final vixRaw = market['vix'] ?? data['vix'] ?? marketState['vix'] ?? 20.0;
    final cycleHoursRaw = coverage['review_hours'] ?? coverage['cycle_h'] ?? 3;

    return AiEngineBriefing(
      regimeHeadline:
          read['regime']?.toString() ??
          read['summary']?.toString() ??
          brief['summary']?.toString() ??
          data['summary']?.toString() ??
          'Live market briefing',
      drivers: drivers,
      confidencePct: confidence,
      riskWatchNote:
          read['watch']?.toString() ??
          read['summary']?.toString() ??
          desk['note']?.toString() ??
          'Risk Desk monitoring macro volatility.',
      newsReportsRead: newsRaw is num ? newsRaw.toInt() : 0,
      eventsRead: eventsRaw is num ? eventsRaw.toInt() : 0,
      totalMarkets: (coverage['markets'] ?? 56) is num
          ? (coverage['markets'] ?? 56).toInt()
          : 56,
      interestRatesTracked:
          (coverage['central_banks'] ?? coverage['rates'] ?? bankRates.length)
              is num
          ? (coverage['central_banks'] ?? coverage['rates'] ?? bankRates.length)
                .toInt()
          : bankRates.length,
      fearIndexVix: vixRaw is num ? vixRaw.toDouble() : 20.0,
      cycleIntervalHours: cycleHoursRaw is num ? cycleHoursRaw.round() : 3,
      nextCycleRemaining: nextDuration,
      analystOnDuty:
          (desk['analyst'] ??
              data['analyst_on'] ??
              desk['analyst_on'] ??
              true) ==
          true,
      riskDeskOnDuty:
          (desk['reviewer'] ?? data['desk_on'] ?? desk['desk_on'] ?? true) ==
          true,
      moodTiles: moodTiles,
      centralBankRates: bankRates,
    );
  }

  // ── Markets & SSE ────────────────────────────────────────────────────

  @override
  Stream<List<MarketInstrument>> watchMarkets() {
    _fetchInstruments();
    if (!_sseActive && _sessionToken != null) {
      _startSse();
    }
    return _marketsController.stream;
  }

  @override
  List<MarketInstrument> currentMarketsSnapshot() => _marketCache;

  void _startSse() {
    _stopSse();
    _sseActive = true;
    _connectSse();
  }

  void _stopSse() {
    _sseActive = false;
    _sseClient?.close();
    _sseClient = null;
    _sseFallbackTimer?.cancel();
    _sseFallbackTimer = null;
    _marketEmitTimer?.cancel();
    _marketEmitTimer = null;
  }

  void _scheduleMarketsEmit() {
    if (_marketsController.isClosed) return;
    final elapsed = DateTime.now().difference(_lastMarketEmitAt);
    const minInterval = Duration(milliseconds: 400);
    if (elapsed >= minInterval) {
      _marketEmitTimer?.cancel();
      _marketEmitTimer = null;
      _lastMarketEmitAt = DateTime.now();
      _marketsController.add(_marketCache);
      return;
    }
    if (_marketEmitTimer?.isActive ?? false) return;
    _marketEmitTimer = Timer(minInterval - elapsed, () {
      _marketEmitTimer = null;
      if (!_marketsController.isClosed) {
        _lastMarketEmitAt = DateTime.now();
        _marketsController.add(_marketCache);
      }
    });
  }

  Future<void> _connectSse() async {
    if (!_sseActive) return;
    try {
      _sseClient = http.Client();
      final request = http.Request(
        'GET',
        Uri.parse('$_baseUrl/api/trade/stream'),
      );
      request.headers.addAll(_headers());

      final response = await _sseClient!.send(request);
      if (response.statusCode != 200) {
        _sseClient?.close();
        _sseClient = null;
        _startFallbackPolling();
        return;
      }

      String buffer = '';
      String currentEvent = '';

      await for (final chunk in response.stream.transform(utf8.decoder)) {
        if (!_sseActive) break;
        buffer += chunk;

        while (buffer.contains('\n\n')) {
          final idx = buffer.indexOf('\n\n');
          final message = buffer.substring(0, idx);
          buffer = buffer.substring(idx + 2);

          for (final line in message.split('\n')) {
            if (line.startsWith('event: ')) {
              currentEvent = line.substring(7).trim();
            } else if (line.startsWith('data: ')) {
              final dataStr = line.substring(6);
              _handleSseData(currentEvent, dataStr);
              currentEvent = '';
            }
          }
        }
      }
    } catch (_) {
      // Connection failed or dropped — fall back to polling
    }

    // If we're still supposed to be active, reconnect or poll
    if (_sseActive) {
      await Future.delayed(const Duration(seconds: 3));
      if (_sseActive) _connectSse();
    }
  }

  void _handleSseData(String event, String dataStr) {
    if (event == 'bye') {
      // Session expired
      unawaited(_handleSessionExpired());
      return;
    }
    if (event == 'hb' || event.isEmpty && dataStr == '{}') return;

    if (event == 'q') {
      try {
        final data = jsonDecode(dataStr) as Map<String, dynamic>;
        final quotes = data['q'] as Map<String, dynamic>? ?? {};
        final isFull = data['full'] == true;

        if (isFull) {
          _applyFullQuotes(quotes);
          _scheduleMarketsEmit();
        } else if (_applyDeltaQuotes(quotes)) {
          _scheduleMarketsEmit();
        }
      } catch (_) {}
    }
  }

  void _applyFullQuotes(Map<String, dynamic> quotes) {
    final updated = <MarketInstrument>[];
    for (final entry in quotes.entries) {
      final sym = entry.key;
      final q = entry.value;
      if (q is! Map<String, dynamic>) continue;
      final existing = _marketCache.where((m) => m.symbol == sym).firstOrNull;

      final bid = ((q['bid'] ?? existing?.bid ?? 0) as num).toDouble();
      final ask = ((q['ask'] ?? existing?.ask ?? 0) as num).toDouble();
      final mid = (q['mid'] as num?)?.toDouble() ?? ((bid + ask) / 2.0);
      final liveSpread = (q['spread_pips'] as num?)?.toDouble();

      if (existing != null) {
        final dayOpen =
            existing.dayOpen ??
            ((existing.changePct != 0 && mid > 0)
                ? mid / (1.0 + existing.changePct / 100.0)
                : null);
        final explicitChg = (q['change_pct'] ?? q['day_change_pct']) as num?;
        final nextChg = explicitChg != null
            ? explicitChg.toDouble()
            : ((dayOpen != null && dayOpen > 0 && mid > 0)
                  ? ((mid - dayOpen) / dayOpen) * 100.0
                  : existing.changePct);
        final lastTickUp = bid >= existing.bid;
        updated.add(
          existing.copyWith(
            bid: bid,
            ask: ask,
            lastTickUp: lastTickUp,
            sparkline: [...existing.sparkline.skip(1), bid],
            changePct: nextChg,
            dayOpen: dayOpen,
            liveSpreadPips: liveSpread ?? existing.liveSpreadPips,
          ),
        );
      } else {
        // New instrument from stream
        final decimals = _guessDecimals(sym, bid);
        updated.add(
          MarketInstrument(
            symbol: sym,
            displayName: q['name']?.toString() ?? sym,
            category: _guessCategory(sym),
            bid: bid,
            ask: ask,
            changePct: ((q['change_pct'] ?? q['day_change_pct'] ?? 0) as num)
                .toDouble(),
            decimals: decimals,
            isFavourite: _favourites.contains(sym),
            sentimentBuyPct: 50,
            aiBias: 'Neutral',
            aiSummary: '',
            sparkline: List.filled(16, bid),
            liveSpreadPips: liveSpread,
          ),
        );
      }
    }
    // Keep existing instruments that weren't in the update
    for (final m in _marketCache) {
      if (!updated.any((u) => u.symbol == m.symbol)) {
        updated.add(m);
      }
    }
    _marketCache = updated;
  }

  bool _applyDeltaQuotes(Map<String, dynamic> quotes) {
    if (quotes.isEmpty) return false;
    bool changed = false;
    _marketCache = _marketCache
        .map((m) {
          final q = quotes[m.symbol];
          if (q is! Map<String, dynamic>) return m;
          final bid = ((q['bid'] ?? m.bid) as num).toDouble();
          final ask = ((q['ask'] ?? m.ask) as num).toDouble();
          final mid = (q['mid'] as num?)?.toDouble() ?? ((bid + ask) / 2.0);
          final liveSpread = (q['spread_pips'] as num?)?.toDouble();
          final dayOpen =
              m.dayOpen ??
              ((m.changePct != 0 && mid > 0)
                  ? mid / (1.0 + m.changePct / 100.0)
                  : null);
          final explicitChg = (q['change_pct'] ?? q['day_change_pct']) as num?;
          final nextChg = explicitChg != null
              ? explicitChg.toDouble()
              : ((dayOpen != null && dayOpen > 0 && mid > 0)
                    ? ((mid - dayOpen) / dayOpen) * 100.0
                    : m.changePct);
          final resolvedSpread = liveSpread ?? m.liveSpreadPips;
          if (bid == m.bid &&
              ask == m.ask &&
              nextChg == m.changePct &&
              resolvedSpread == m.liveSpreadPips) {
            return m;
          }
          changed = true;
          return m.copyWith(
            bid: bid,
            ask: ask,
            lastTickUp: bid >= m.bid,
            sparkline: bid == m.bid
                ? m.sparkline
                : [...m.sparkline.skip(1), bid],
            changePct: nextChg,
            dayOpen: dayOpen,
            liveSpreadPips: resolvedSpread,
          );
        })
        .toList(growable: false);
    return changed;
  }

  void _startFallbackPolling() {
    _sseFallbackTimer?.cancel();
    _sseFallbackTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!_sseActive) return;
      try {
        final data = await _get(
          '/api/trade/quotes?symbols=${_marketCache.map((m) => m.symbol).join(",")}',
        );
        final quotes = data['quotes'] as Map<String, dynamic>? ?? {};
        if (_applyDeltaQuotes(quotes)) {
          _scheduleMarketsEmit();
        }
      } catch (_) {}
    });
  }

  int _guessDecimals(String sym, double price) {
    if (sym.contains('JPY')) return 3;
    if (price > 500) return 2;
    if (price > 10) return 2;
    return 5;
  }

  MarketCategory _guessCategory(String sym) {
    if (sym.startsWith('XAU') ||
        sym.startsWith('XAG') ||
        sym.startsWith('XPT') ||
        sym.startsWith('XPD') ||
        sym.startsWith('XCU')) {
      return MarketCategory.metals;
    }
    if (sym.contains('OIL') || sym.contains('GAS')) {
      return MarketCategory.energy;
    }
    if (sym.startsWith('BTC') ||
        sym.startsWith('ETH') ||
        sym.startsWith('SOL') ||
        sym.startsWith('XRP') ||
        sym.startsWith('BNB') ||
        sym.startsWith('ADA') ||
        sym.startsWith('DOGE') ||
        sym.startsWith('LTC')) {
      return MarketCategory.crypto;
    }
    if (sym == 'SPX' ||
        sym == 'NDX' ||
        sym == 'US30' ||
        sym.contains('40') ||
        sym.contains('100') ||
        sym.contains('200') ||
        sym.contains('225') ||
        sym.contains('50') ||
        sym == 'EU50') {
      return MarketCategory.indices;
    }
    return MarketCategory.forex;
  }

  // ── Instruments (fetch full catalogue for initial load) ──────────────

  Future<void> _fetchInstruments() async {
    try {
      final data = await _get('/api/trade/instruments');
      final instruments = data['instruments'] as List? ?? [];
      final newMarkets = <MarketInstrument>[];
      for (final inst in instruments) {
        if (inst is Map<String, dynamic>) {
          final sym = inst['symbol']?.toString() ?? '';
          final live = inst['live'] as Map<String, dynamic>?;
          final existing = _marketCache
              .where((m) => m.symbol == sym)
              .firstOrNull;
          final bid =
              ((live?['bid'] ?? inst['bid'] ?? existing?.bid ?? 0) as num)
                  .toDouble();
          final ask =
              ((live?['ask'] ?? inst['ask'] ?? existing?.ask ?? 0) as num)
                  .toDouble();
          final liveSpread = (live?['spread_pips'] as num?)?.toDouble();
          final pipSize = (inst['pip'] as num?)?.toDouble();
          final changePct =
              ((inst['change_pct'] ??
                          inst['day_change_pct'] ??
                          existing?.changePct ??
                          0)
                      as num)
                  .toDouble();
          double? dayOpen = (inst['day_open'] as num?)?.toDouble();
          if (dayOpen == null && bid > 0 && changePct != 0) {
            final mid = (bid + ask) / 2.0;
            dayOpen = mid / (1.0 + changePct / 100.0);
          }
          final decimalsRaw =
              inst['digits'] ??
              inst['decimals'] ??
              inst['decimal_places'] ??
              _guessDecimals(sym, bid);
          final catStr = (inst['category'] ?? '').toString().toLowerCase();
          final category = switch (catStr) {
            'forex' => MarketCategory.forex,
            'metals' => MarketCategory.metals,
            'energy' => MarketCategory.energy,
            'indices' => MarketCategory.indices,
            'crypto' => MarketCategory.crypto,
            _ => _guessCategory(sym),
          };

          newMarkets.add(
            MarketInstrument(
              symbol: sym,
              displayName:
                  inst['name']?.toString() ??
                  inst['display_name']?.toString() ??
                  existing?.displayName ??
                  sym,
              category: category,
              bid: bid,
              ask: ask,
              changePct: changePct,
              decimals: decimalsRaw is int
                  ? decimalsRaw
                  : (decimalsRaw as num).toInt(),
              isFavourite: _favourites.contains(sym),
              sentimentBuyPct: ((inst['sentiment_buy'] ?? 50) as num)
                  .toDouble(),
              aiBias: inst['ai_bias']?.toString() ?? 'Neutral',
              aiSummary: inst['ai_summary']?.toString() ?? '',
              sparkline: existing?.sparkline ?? List.filled(16, bid),
              dayOpen: dayOpen,
              pipSize: pipSize,
              liveSpreadPips: liveSpread ?? existing?.liveSpreadPips,
              contractSize:
                  (inst['contract'] as num?)?.toDouble() ??
                  existing?.contractSize,
              quoteCurrency:
                  inst['quote']?.toString() ?? existing?.quoteCurrency,
              minLot: ((inst['min_lot'] ?? 0.01) as num).toDouble(),
              maxLot: ((inst['max_lots'] ?? 50.0) as num).toDouble(),
              lotStep: ((inst['lot_step'] ?? 0.01) as num).toDouble(),
            ),
          );
        }
      }
      if (newMarkets.isNotEmpty) {
        _marketCache = newMarkets;
        if (!_marketsController.isClosed) {
          _marketsController.add(_marketCache);
        }
      }
    } catch (_) {
      // If instruments fail, keep existing cache
    }
  }

  // ── Candles ──────────────────────────────────────────────────────────

  @override
  Future<List<CandleBar>> fetchCandles(
    String symbol,
    ChartTimeframe timeframe,
  ) async {
    final tfLabel = timeframe.label;
    final key = '$symbol|$tfLabel';
    try {
      final data = await _get(
        '/api/trade/candles?symbol=$symbol&tf=$tfLabel&limit=400',
      );
      final candles = data['candles'] as List? ?? [];
      if (candles.isEmpty) {
        _fallbackCandleKeys.add(key);
        return _generateFallbackCandles(symbol, timeframe);
      }
      _fallbackCandleKeys.remove(key);
      return candles.map((c) {
        final m = c as Map<String, dynamic>;
        return CandleBar(
          time: DateTime.fromMillisecondsSinceEpoch(
            ((m['time'] ?? m['t'] ?? 0) * 1000).toInt(),
          ),
          open: (m['open'] ?? m['o'] ?? 0).toDouble(),
          high: (m['high'] ?? m['h'] ?? 0).toDouble(),
          low: (m['low'] ?? m['l'] ?? 0).toDouble(),
          close: (m['close'] ?? m['c'] ?? 0).toDouble(),
          volume: (m['volume'] ?? m['v'] ?? 0).toDouble(),
        );
      }).toList();
    } catch (e) {
      // If candle fetch fails, generate mock candles as fallback
      _fallbackCandleKeys.add(key);
      return _generateFallbackCandles(symbol, timeframe);
    }
  }

  @override
  bool isCandleFallback(String symbol, ChartTimeframe timeframe) =>
      _fallbackCandleKeys.contains('$symbol|${timeframe.label}');

  List<CandleBar> _generateFallbackCandles(
    String symbol,
    ChartTimeframe timeframe,
  ) {
    final inst = _marketCache.where((m) => m.symbol == symbol).firstOrNull;
    if (inst == null) return [];

    final r = Random(symbol.codeUnits.fold<int>(0, (a, b) => a + b));
    const count = 72;
    final now = DateTime.now();
    final tfScale = sqrt(max(1, timeframe.duration.inMinutes) / 60.0)
        .clamp(0.45, 3.0);
    final stepVol = max(1e-5, inst.bid * 0.0022 * tfScale);

    final reversed = <CandleBar>[];
    var nextClose = inst.bid;
    for (int i = 0; i < count; i++) {
      final t = now.subtract(timeframe.duration * i);
      final delta = (r.nextDouble() - 0.47) * stepVol;
      final open = max(0.0001, nextClose - delta);
      final close = nextClose;
      final wickUp = (0.15 + r.nextDouble() * 0.55) * stepVol;
      final wickDown = (0.15 + r.nextDouble() * 0.55) * stepVol;
      final high = max(open, close) + wickUp;
      final low = max(0.0001, min(open, close) - wickDown);
      final vol = 180 + r.nextDouble() * 820;
      reversed.add(
        CandleBar(
          time: t,
          open: open,
          high: high,
          low: low,
          close: close,
          volume: vol,
        ),
      );
      nextClose = open;
    }
    return reversed.reversed.toList(growable: false);
  }

  // ── Favourites (local-only) ─────────────────────────────────────────

  @override
  Future<void> toggleFavourite(String symbol) async {
    if (_favourites.contains(symbol)) {
      _favourites.remove(symbol);
    } else {
      _favourites.add(symbol);
    }
    await _saveFavourites();
    _marketCache = _marketCache
        .map(
          (m) =>
              m.symbol == symbol ? m.copyWith(isFavourite: !m.isFavourite) : m,
        )
        .toList(growable: false);
    if (!_marketsController.isClosed) {
      _marketsController.add(_marketCache);
    }
  }

  // ── Account ──────────────────────────────────────────────────────────

  @override
  Future<AccountSummary> fetchAccountSummary(AccountMode requestedMode) async {
    try {
      final data = await _getTradeAccountDeduped();
      final balance = ((data['balance'] ?? 0) as num).toDouble();
      final openPnl = ((data['open_pnl'] ?? 0) as num).toDouble();
      final margin = ((data['margin'] ?? 0) as num).toDouble();
      final withdrawable = ((data['withdrawable'] ?? 0) as num).toDouble();
      final positions = data['positions'] as List? ?? [];
      final aiCount = positions
          .where((p) => p is Map && (p['by'] == 'ai' || p['actor'] == 'ai'))
          .length;
      final totals = data['totals'] as Map<String, dynamic>? ?? {};
      final closedPl = totals['realized'] != null
          ? (totals['realized'] as num).toDouble()
          : (((totals['you']?['pnl'] ?? 0) as num) +
                    ((totals['ai']?['pnl'] ?? 0) as num))
                .toDouble();
      final serverIsLive = data['account_mode'] != 'practice';
      final aiEnabled = data['mode'] == 'ai';

      // When the user previews Real while the server account is still Practice,
      // show actual confirmed real USDT (not the virtual practice balance).
      if (requestedMode == AccountMode.real && !serverIsLive) {
        double realCash = 0.0;
        try {
          final portfolio = await _get('/api/portfolio');
          realCash = ((portfolio['real_cash'] ?? 0) as num).toDouble();
        } catch (_) {}
        return AccountSummary(
          mode: AccountMode.real,
          balance: realCash,
          usedMargin: 0.0,
          closedPl: 0.0,
          openPl: 0.0,
          activeAiTrades: 0,
          aiTradingEnabled: aiEnabled,
          serverIsLive: false,
          realCash: realCash,
          withdrawable: 0.0,
        );
      }

      // When the server account has graduated permanently to Real USDT,
      // practice mode is retired so real and virtual funds never mix.
      if (requestedMode == AccountMode.practice && serverIsLive) {
        return AccountSummary(
          mode: AccountMode.practice,
          balance: 0.0,
          usedMargin: 0.0,
          closedPl: 0.0,
          openPl: 0.0,
          activeAiTrades: 0,
          aiTradingEnabled: aiEnabled,
          serverIsLive: true,
          realCash: balance,
          withdrawable: withdrawable,
        );
      }

      return AccountSummary(
        mode: requestedMode,
        balance: balance,
        usedMargin: margin,
        closedPl: closedPl,
        openPl: openPnl,
        activeAiTrades: aiCount,
        aiTradingEnabled: aiEnabled,
        serverIsLive: serverIsLive,
        realCash: serverIsLive ? balance : 0.0,
        withdrawable: serverIsLive ? withdrawable : 0.0,
      );
    } catch (e) {
      // Fallback: try portfolio endpoint
      try {
        final data = await _get('/api/portfolio');
        final serverIsLive = data['mode'] != 'practice';
        final cash = ((data['cash'] ?? data['balance'] ?? 0) as num).toDouble();
        final realCash = ((data['real_cash'] ?? 0) as num).toDouble();
        if (requestedMode == AccountMode.real && !serverIsLive) {
          return AccountSummary(
            mode: AccountMode.real,
            balance: realCash,
            usedMargin: 0.0,
            closedPl: 0.0,
            openPl: 0.0,
            activeAiTrades: 0,
            serverIsLive: false,
            realCash: realCash,
            withdrawable: 0.0,
          );
        }
        return AccountSummary(
          mode: requestedMode,
          balance: cash,
          usedMargin: ((data['margin'] ?? 0) as num).toDouble(),
          closedPl: ((data['money']?['realized'] ?? 0) as num).toDouble(),
          openPl: ((data['money']?['open_pnl'] ?? 0) as num).toDouble(),
          activeAiTrades: 0,
          serverIsLive: serverIsLive,
          realCash: serverIsLive ? cash : realCash,
          withdrawable: serverIsLive ? cash : 0.0,
        );
      } catch (_) {
        rethrow;
      }
    }
  }

  // ── Positions ────────────────────────────────────────────────────────

  @override
  Future<List<TradePosition>> fetchPositions(AccountMode mode) async {
    final data = await _getTradeAccountDeduped();
    final positions = data['positions'] as List? ?? [];
    final orders = data['orders'] as List? ?? [];

    final result = <TradePosition>[];

    for (final p in positions) {
      if (p is Map<String, dynamic>) {
        result.add(_parsePosition(p, isOpen: true));
      }
    }

    for (final o in orders) {
      if (o is Map<String, dynamic>) {
        result.add(_parsePosition(o, isOpen: false, isPending: true));
      }
    }

    // Also fetch history
    try {
      final histData = await _get('/api/trade/history');
      final closed = histData['trades'] as List? ?? [];
      for (final h in closed) {
        if (h is Map<String, dynamic>) {
          result.add(_parsePosition(h, isOpen: false));
        }
      }
    } catch (_) {}

    return result;
  }

  TradePosition _parsePosition(
    Map<String, dynamic> p, {
    required bool isOpen,
    bool isPending = false,
  }) {
    final sideStr = (p['side'] ?? p['direction'] ?? 'buy')
        .toString()
        .toLowerCase();
    final side = sideStr == 'sell' ? OrderSide.sell : OrderSide.buy;

    final typeStr = (p['type'] ?? p['kind'] ?? 'market').toString().toLowerCase();
    final orderType = typeStr.contains('stop_limit') ||
            typeStr.contains('stop limit') ||
            typeStr.contains('stop-limit')
        ? OrderType.stopLimit
        : typeStr.contains('limit')
        ? OrderType.limit
        : typeStr.contains('stop')
        ? OrderType.stop
        : OrderType.market;

    final actorStr = (p['by'] ?? p['actor'] ?? p['who'] ?? 'user')
        .toString()
        .toLowerCase();
    final actor = actorStr == 'ai' ? TradeActor.ai : TradeActor.user;

    final openedAt = p['opened_at'] ?? p['open_time'] ?? p['created_at'];
    final closedAt = p['closed_at'] ?? p['close_time'];

    return TradePosition(
      id: (p['id'] ?? p['position_id'] ?? p['order_id'] ?? '').toString(),
      symbol: p['symbol']?.toString() ?? '',
      side: side,
      orderType: orderType,
      actor: actor,
      lots: ((p['lots'] ?? p['volume'] ?? 0) as num).toDouble(),
      entryPrice: ((p['entry'] ?? p['open_price'] ?? p['price'] ?? 0) as num)
          .toDouble(),
      currentPrice:
          ((p['current'] ??
                      p['price'] ??
                      p['close_price'] ??
                      p['exit'] ??
                      p['entry'] ??
                      0)
                  as num)
              .toDouble(),
      openedAt: _parseTime(openedAt),
      isOpen: isOpen,
      isPending: isPending,
      limitPrice: (p['limit_price'] as num?)?.toDouble(),
      stopLoss: (p['sl'] ?? p['stop_loss']) != null
          ? ((p['sl'] ?? p['stop_loss']) as num).toDouble()
          : null,
      takeProfit: (p['tp'] ?? p['take_profit']) != null
          ? ((p['tp'] ?? p['take_profit']) as num).toDouble()
          : null,
      trailingStopPips: (p['trail_pips'] ?? p['trail']) != null
          ? ((p['trail_pips'] ?? p['trail']) as num).toInt()
          : null,
      closedAt: closedAt != null ? _parseTime(closedAt) : null,
      realizedPl: p['pnl'] != null ? (p['pnl'] as num).toDouble() : null,
      analystReason: p['analyst_reason']?.toString(),
      riskDeskNote: p['risk_desk_note']?.toString(),
    );
  }

  DateTime _parseTime(dynamic t) {
    if (t is num) {
      return DateTime.fromMillisecondsSinceEpoch((t * 1000).toInt());
    }
    if (t is String) {
      return DateTime.tryParse(t) ?? DateTime.now();
    }
    return DateTime.now();
  }

  // ── Trading Actions ──────────────────────────────────────────────────

  @override
  Future<TradePosition> placeOrder({
    required AccountMode mode,
    required String symbol,
    required OrderSide side,
    required OrderType orderType,
    required double lots,
    double? limitOrStopPrice,
    double? stopLoss,
    double? takeProfit,
    int? trailingStopPips,
  }) async {
    final kindStr = switch (orderType) {
      OrderType.market => 'MARKET',
      OrderType.limit => 'LIMIT',
      OrderType.stop => 'STOP',
      OrderType.stopLimit => 'STOP_LIMIT',
    };
    final cleanLots = double.parse(lots.toStringAsFixed(2));
    final body = <String, dynamic>{
      'symbol': symbol,
      'side': side == OrderSide.buy ? 'BUY' : 'SELL',
      'type': kindStr,
      'lots': cleanLots,
    };
    if (limitOrStopPrice != null) {
      body['price'] = limitOrStopPrice;
      if (orderType == OrderType.stopLimit) {
        body['limit_price'] = limitOrStopPrice;
      }
    }
    if (stopLoss != null) body['sl'] = stopLoss;
    if (takeProfit != null) body['tp'] = takeProfit;
    if (trailingStopPips != null) body['trail_pips'] = trailingStopPips;

    final data = await _post('/api/trade/order', body);
    return TradePosition(
      id:
          (data['id'] ??
                  data['position_id'] ??
                  data['order_id'] ??
                  'ord-${DateTime.now().millisecondsSinceEpoch}')
              .toString(),
      symbol: symbol,
      side: side,
      orderType: orderType,
      actor: TradeActor.user,
      lots: cleanLots,
      entryPrice:
          ((data['entry'] ?? data['price'] ?? limitOrStopPrice ?? 0) as num)
              .toDouble(),
      currentPrice:
          ((data['entry'] ?? data['price'] ?? limitOrStopPrice ?? 0) as num)
              .toDouble(),
      openedAt: DateTime.now(),
      isOpen: orderType == OrderType.market,
      isPending: orderType != OrderType.market,
      stopLoss: stopLoss,
      takeProfit: takeProfit,
      trailingStopPips: trailingStopPips,
    );
  }

  @override
  Future<void> closePosition(AccountMode mode, String positionId) async {
    await _post('/api/trade/close', {'position_id': positionId});
  }

  @override
  Future<void> modifyPositionSlTp({
    required AccountMode mode,
    required String positionId,
    double? stopLoss,
    double? takeProfit,
    int? trailingStopPips,
    bool clearStopLoss = false,
    bool clearTakeProfit = false,
    bool clearTrailing = false,
  }) async {
    final body = <String, dynamic>{'position_id': positionId};
    if (clearStopLoss) {
      body['sl'] = null;
    } else if (stopLoss != null) {
      body['sl'] = stopLoss;
    }
    if (clearTakeProfit) {
      body['tp'] = null;
    } else if (takeProfit != null) {
      body['tp'] = takeProfit;
    }
    if (clearTrailing) {
      body['trail_pips'] = null;
    } else if (trailingStopPips != null) {
      body['trail_pips'] = trailingStopPips;
    }
    await _post('/api/trade/modify', body);
  }

  @override
  Future<String> reversePosition(AccountMode mode, String positionId) async {
    final data = await _post('/api/trade/reverse', {
      'position_id': positionId,
    });
    if (data['note'] != null && data['note'].toString().isNotEmpty) {
      return data['note'].toString();
    }
    return data['reversed'] == true
        ? 'Position reversed cleanly.'
        : 'Position closed.';
  }

  @override
  Future<int> closeAllPositions(
    AccountMode mode, {
    String which = 'all',
    String? symbol,
  }) async {
    final body = <String, dynamic>{'which': which};
    if (symbol != null && symbol.isNotEmpty) {
      body['symbol'] = symbol;
    }
    final data = await _post('/api/trade/close-many', body);
    return (data['closed'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<void> cancelPendingOrder(AccountMode mode, String orderId) async {
    final parsedId = int.tryParse(orderId) ?? orderId;
    await _post('/api/trade/order/cancel', {'order_id': parsedId});
  }

  @override
  Future<void> modifyPendingOrder({
    required AccountMode mode,
    required String orderId,
    required double lots,
    required double price,
    double? limitPrice,
    double? stopLoss,
    double? takeProfit,
  }) async {
    final parsedId = int.tryParse(orderId) ?? orderId;
    final body = <String, dynamic>{
      'order_id': parsedId,
      'lots': double.parse(lots.toStringAsFixed(2)),
      'price': price,
      'sl': stopLoss,
      'tp': takeProfit,
    };
    if (limitPrice != null) body['limit_price'] = limitPrice;
    await _post('/api/trade/order/modify', body);
  }

  @override
  Future<TraderSentiment> fetchSentiment(String symbol) async {
    try {
      final data = await _get('/api/trade/sentiment?symbol=$symbol');
      final available = data['available'] == true;
      return TraderSentiment(
        symbol: data['symbol']?.toString() ?? symbol,
        available: available,
        longPct: ((data['long_pct'] ?? 50) as num).toInt(),
        shortPct: ((data['short_pct'] ?? 50) as num).toInt(),
        traders: ((data['traders'] ?? 0) as num).toInt(),
        reason: data['reason']?.toString(),
      );
    } catch (_) {
      return TraderSentiment(symbol: symbol, available: false);
    }
  }

  @override
  Future<LiveAiView> fetchAiView() async {
    try {
      final data = await _get('/api/trade/ai-view');
      final marketRead = data['market_read'] as Map<String, dynamic>?;
      final rawLegs = data['legs'] as List? ?? [];
      final legs = rawLegs
          .whereType<Map<String, dynamic>>()
          .map(
            (l) => AiViewLeg(
              symbol: l['symbol']?.toString() ?? '',
              side: l['side']?.toString() ?? '',
              weight: (l['weight'] as num?)?.toDouble(),
              reason: l['reason']?.toString() ?? '',
            ),
          )
          .toList();
      return LiveAiView(
        acting: data['acting'] == true,
        decided: data['decided'] == true,
        stance: data['stance']?.toString() ?? '',
        note: data['note']?.toString() ?? '',
        confidence: (data['confidence'] as num?)?.toDouble(),
        marketRegime: marketRead?['regime']?.toString(),
        marketSummary: marketRead?['summary']?.toString(),
        legs: legs,
        aiNeeds: ((data['ai_needs'] ?? 0) as num).toDouble(),
        aiMin: ((data['ai_min'] ?? 2000) as num).toDouble(),
      );
    } catch (_) {
      return const LiveAiView(
        acting: false,
        decided: false,
        stance: '',
        note: '',
      );
    }
  }

  @override
  Future<List<PriceAlert>> fetchAlerts() async {
    final data = await _getTradeAccountDeduped();
    final raw = data['alerts'] as List? ?? [];
    return raw.whereType<Map<String, dynamic>>().map((a) {
      return PriceAlert(
        id: (a['id'] ?? '').toString(),
        symbol: a['symbol']?.toString() ?? '',
        direction: a['direction']?.toString() ?? 'ABOVE',
        price: ((a['price'] ?? 0) as num).toDouble(),
        status: a['status']?.toString() ?? 'ACTIVE',
        createdAt: _parseTime(a['created_at']),
        hitPrice: (a['hit_price'] as num?)?.toDouble(),
        decimals: ((a['digits'] ?? 5) as num).toInt(),
      );
    }).toList();
  }

  @override
  Future<PriceAlert> createPriceAlert({
    required String symbol,
    required double price,
  }) async {
    final data = await _post('/api/trade/alert', {
      'symbol': symbol,
      'price': price,
    });
    final inst = _marketCache.where((m) => m.symbol == symbol).firstOrNull;
    return PriceAlert(
      id: (data['id'] ?? '').toString(),
      symbol: data['symbol']?.toString() ?? symbol,
      direction: data['direction']?.toString() ?? 'ABOVE',
      price: ((data['price'] ?? price) as num).toDouble(),
      status: 'ACTIVE',
      createdAt: DateTime.now(),
      decimals: inst?.decimals ?? 5,
    );
  }

  @override
  Future<void> cancelPriceAlert(String alertId) async {
    final parsedId = int.tryParse(alertId) ?? alertId;
    await _post('/api/trade/alert/cancel', {'alert_id': parsedId});
  }

  // ── AI Settings ──────────────────────────────────────────────────────

  @override
  Future<AiSettings> fetchAiSettings() async {
    try {
      final data = await _get('/api/book');
      final settings = data['settings'] as Map<String, dynamic>? ?? {};
      return _parseAiSettings(settings, data);
    } catch (_) {
      // Return defaults if endpoint fails
      return const AiSettings(
        enabled: false,
        intensity: AiIntensity.balanced,
        leverage: 5,
        tradingBudgetUsd: 5000.0,
        slPreset: AiStopLossPreset.standard,
        closeAuthority: AiCloseAuthority.userOnly,
        valueAlertLossPct: 30,
      );
    }
  }

  AiSettings _parseAiSettings(
    Map<String, dynamic> settings,
    Map<String, dynamic> data,
  ) {
    final intensity = switch (settings['risk_profile']?.toString()) {
      'conservative' => AiIntensity.conservative,
      'dynamic' => AiIntensity.dynamicMode,
      _ => AiIntensity.balanced,
    };

    final slPreset = switch (settings['stop_style']?.toString()) {
      'tight' => AiStopLossPreset.tight,
      'wide' => AiStopLossPreset.wide,
      'off' => AiStopLossPreset.off,
      _ => AiStopLossPreset.standard,
    };

    final aiCloses = settings['ai_closes'] == true;

    return AiSettings(
      enabled: data['auto_trade'] == true || data['mode'] == 'ai',
      intensity: intensity,
      leverage: (settings['leverage'] ?? 5) is num
          ? (settings['leverage'] ?? 5).toInt()
          : 5,
      tradingBudgetUsd: (data['budget'] ?? settings['budget'] ?? 5000)
          .toDouble(),
      slPreset: slPreset,
      closeAuthority: aiCloses
          ? AiCloseAuthority.aiAsWell
          : AiCloseAuthority.userOnly,
      valueAlertLossPct: (settings['value_alert'] ?? 30) is num
          ? (settings['value_alert'] ?? 30).toInt()
          : 30,
    );
  }

  @override
  Future<AiSettings> updateAiSettings(AiSettings next) async {
    // Send multiple API calls for each setting
    try {
      await _post('/api/risk-settings', {
        'leverage': next.leverage,
        'risk_profile': next.intensity.label.toLowerCase(),
        'stop_style': next.slPreset.label.toLowerCase(),
        'ai_closes': next.closeAuthority == AiCloseAuthority.aiAsWell,
        'value_alert': next.valueAlertLossPct,
      });
    } catch (_) {}

    try {
      await _post('/api/auto-trade', {'on': next.enabled});
    } catch (_) {}

    try {
      await _post('/api/allocation', {'amount': next.tradingBudgetUsd});
    } catch (_) {}

    try {
      await _post('/api/trade/leverage', {'leverage': next.leverage});
    } catch (_) {}

    return next;
  }

  @override
  Future<void> setTradingMode({required bool aiEnabled}) async {
    await _post('/api/auto-trade', {'on': aiEnabled});
  }

  @override
  Future<List<AiDecisionLog>> fetchAiDecisionLogs() async {
    try {
      final data = await _get('/api/engine');
      final history = data['history'] as List? ?? [];
      return history.map((h) {
        final m = h as Map<String, dynamic>;
        return AiDecisionLog(
          id: (m['id'] ?? '').toString(),
          symbol: m['symbol']?.toString() ?? '',
          action: m['action']?.toString() ?? '',
          approved: m['approved'] == true || m['status'] == 'approved',
          analystReason:
              m['analyst']?.toString() ?? m['reason']?.toString() ?? '',
          riskDeskReview:
              m['risk_desk']?.toString() ?? m['review']?.toString() ?? '',
          timestamp: _parseTime(m['time'] ?? m['timestamp'] ?? m['at']),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  // ── Wallet ───────────────────────────────────────────────────────────

  @override
  Future<List<WalletTransaction>> fetchWalletTransactions() async {
    try {
      final data = await _get('/api/ledger');
      final trading = data['trading'] as List? ?? [];
      final practice = data['practice'] as List? ?? [];
      final all = [...trading, ...practice];
      return all.map((t) {
        final m = t as Map<String, dynamic>;
        final kindStr = (m['kind'] ?? m['type'] ?? '').toString().toLowerCase();
        final minor = m['amount_minor'];
        final double amountUsd;
        if (minor is num) {
          amountUsd = minor.toDouble().abs() / 100.0;
        } else {
          amountUsd = ((m['amount'] ?? m['usd'] ?? 0) as num).toDouble().abs();
        }
        final isPnl = kindStr == 'pnl';
        final isWithdrawal =
            kindStr.contains('withdraw') ||
            kindStr.contains('exit') ||
            (minor is num && minor < 0);
        final memo = m['memo']?.toString() ?? '';
        final refStr = m['ref']?.toString() ?? '';
        final isPractice =
            refStr.startsWith('practice:') ||
            memo.toLowerCase().contains('practice') ||
            practice.contains(t);
        final networkLabel = m['network']?.toString() ??
            (isPnl
                ? (isPractice ? 'Practice P/L' : 'Trade P/L')
                : (isPractice ? 'Practice Ledger' : 'USDT (TRC-20)'));
        return WalletTransaction(
          id: (m['id'] ?? refStr).toString(),
          type: isWithdrawal ? WalletTxType.withdrawal : WalletTxType.deposit,
          amountUsd: amountUsd,
          network: networkLabel,
          address: m['address']?.toString() ?? '',
          txHash: m['tx_hash']?.toString() ?? (memo.isNotEmpty ? memo : refStr),
          status: m['status'] != null
              ? ((m['status'].toString()).contains('confirm')
                    ? WalletTxStatus.confirmed
                    : (m['status'].toString()).contains('complete')
                    ? WalletTxStatus.completed
                    : WalletTxStatus.pending)
              : WalletTxStatus.confirmed,
          createdAt: _parseTime(m['created_at'] ?? m['time']),
        );
      }).toList();
    } catch (_) {
      // Fallback to deposit/withdrawal endpoints
      final deposits = <WalletTransaction>[];
      try {
        final depData = await _get('/api/deposit');
        final invoices = depData['invoices'] as List? ?? [];
        for (final inv in invoices) {
          if (inv is Map<String, dynamic>) {
            deposits.add(
              WalletTransaction(
                id: (inv['ref'] ?? '').toString(),
                type: WalletTxType.deposit,
                amountUsd: (inv['amount_usd'] ?? inv['amount'] ?? 0).toDouble(),
                network: 'USDT (TRC-20)',
                address: inv['address']?.toString() ?? '',
                txHash: inv['ref']?.toString() ?? '',
                status: WalletTxStatus.pending,
                createdAt: _parseTime(inv['created_at'] ?? inv['time']),
              ),
            );
          }
        }
      } catch (_) {}
      return deposits;
    }
  }

  @override
  Future<String> topUpPracticeFunds({required double amountUsd}) async {
    final data = await _post('/api/practice/topup', {'amount': amountUsd});
    return data['message']?.toString() ??
        '\$${amountUsd.toStringAsFixed(0)} practice funds added.';
  }

  @override
  Future<WalletTransaction> requestDeposit({required double amountUsd}) async {
    final data = await _post('/api/deposit', {'amount': amountUsd});
    final invoice = data['invoice'] as Map<String, dynamic>? ?? data;
    return WalletTransaction(
      id: (invoice['ref'] ?? 'dep-${DateTime.now().millisecondsSinceEpoch}')
          .toString(),
      type: WalletTxType.deposit,
      amountUsd: amountUsd,
      network: 'USDT (TRC-20)',
      address: invoice['address']?.toString() ?? '',
      txHash: invoice['ref']?.toString() ?? 'Pending Tron confirmation...',
      status: WalletTxStatus.pending,
      createdAt: DateTime.now(),
    );
  }

  @override
  Future<WalletTransaction> requestWithdrawal({
    required double amountUsd,
    required String trc20Address,
    String? code,
  }) async {
    final body = <String, dynamic>{
      'amount': double.parse(amountUsd.toStringAsFixed(2)),
      'scope': 'PARTIAL',
      'payout_to': trc20Address,
    };
    final cleanCode = code?.trim() ?? '';
    if (cleanCode.isNotEmpty) {
      body['code'] = cleanCode;
    }
    final data = await _post('/api/exit-request', body);
    return WalletTransaction(
      id: (data['id'] ?? 'wd-${DateTime.now().millisecondsSinceEpoch}')
          .toString(),
      type: WalletTxType.withdrawal,
      amountUsd: (data['amount'] as num?)?.toDouble() ?? amountUsd,
      network: 'USDT (TRC-20)',
      address: trc20Address,
      txHash: 'Processing...',
      status: WalletTxStatus.pending,
      createdAt: DateTime.now(),
    );
  }

  // ── Push Notification Token Sync ─────────────────────────────────────

  @override
  Future<String> registerDeviceToken({
    required String token,
    required String platform,
  }) async {
    if (token.isEmpty) {
      const msg = 'Skipped: empty FCM token';
      debugPrint('[SmartForex Push] $msg');
      return msg;
    }
    if (_sessionToken == null) {
      const msg = 'Skipped: not signed in (no sp_session cookie)';
      debugPrint('[SmartForex Push] $msg');
      return msg;
    }
    try {
      final res = await _post('/api/device/token', {
        'token': token,
        'platform': platform,
      });
      final msg = '200 ${jsonEncode(res)}';
      debugPrint('[SmartForex Push] POST /api/device/token -> $msg');
      return msg;
    } catch (e) {
      final msg = 'Failed: $e';
      debugPrint('[SmartForex Push] POST /api/device/token -> $msg');
      return msg;
    }
  }

  @override
  Future<void> unregisterDeviceToken(String token) async {
    if (token.isEmpty || _sessionToken == null) return;
    try {
      await _post('/api/device/token/remove', {'token': token});
    } catch (_) {}
  }

  // ── Dispose ──────────────────────────────────────────────────────────

  @override
  void dispose() {
    _stopSse();
    _marketsController.close();
    _client.close();
  }
}

/// Typed API error with status code.
class ApiException implements Exception {
  const ApiException(
    this.message,
    this.statusCode, {
    this.needCode = false,
    this.email,
  });

  final String message;
  final int statusCode;
  final bool needCode;
  final String? email;

  @override
  String toString() => message;
}
