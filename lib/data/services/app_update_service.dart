import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

/// GitHub repository hosting releases and `version.json` for self-hosted OTA updates.
const String kGithubOwner = 'Khushboo-79';
const String kGithubRepo = 'Smart-forex-app';

const List<String> kUpdateManifestUrls = [
  'https://api.github.com/repos/$kGithubOwner/$kGithubRepo/contents/version.json',
  'https://raw.githubusercontent.com/$kGithubOwner/$kGithubRepo/main/version.json',
  'https://github.com/$kGithubOwner/$kGithubRepo/releases/latest/download/version.json',
];

const String kGithubLatestReleaseApiUrl =
    'https://api.github.com/repos/$kGithubOwner/$kGithubRepo/releases/latest';

/// Parsed remote release metadata from `version.json`.
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersion,
    required this.latestBuild,
    required this.minSupportedBuild,
    required this.forceUpdate,
    required this.apkUrl,
    required this.sha256,
    required this.notes,
    required this.currentVersion,
    required this.currentBuild,
  });

  final String latestVersion;
  final int latestBuild;
  final int minSupportedBuild;
  final bool forceUpdate;
  final String apkUrl;
  final String sha256;
  final String notes;
  final String currentVersion;
  final int currentBuild;

  bool get hasUpdate =>
      apkUrl.isNotEmpty &&
      (latestBuild > currentBuild ||
          _compareSemver(latestVersion, currentVersion) > 0);
  bool get isRequired =>
      hasUpdate && (forceUpdate || currentBuild < minSupportedBuild);

  static int _compareSemver(String a, String b) {
    final pa = a.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final pb = b.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va != vb) return va.compareTo(vb);
    }
    return 0;
  }

  factory AppUpdateInfo.fromJson(
    Map<String, dynamic> json, {
    required String currentVersion,
    required int currentBuild,
  }) {
    final latestBuildRaw = json['latest_build'] ?? json['build'] ?? 0;
    final minBuildRaw = json['min_supported_build'] ?? 1;
    return AppUpdateInfo(
      latestVersion: (json['latest_version'] ?? json['version'] ?? '').toString(),
      latestBuild: latestBuildRaw is num
          ? latestBuildRaw.toInt()
          : int.tryParse(latestBuildRaw.toString()) ?? 0,
      minSupportedBuild: minBuildRaw is num
          ? minBuildRaw.toInt()
          : int.tryParse(minBuildRaw.toString()) ?? 1,
      forceUpdate: json['force_update'] == true || json['force'] == true,
      apkUrl: (json['apk_url'] ?? '').toString().trim(),
      sha256: (json['sha256'] ?? '').toString().trim().toLowerCase(),
      notes: (json['notes'] ?? '').toString().trim(),
      currentVersion: currentVersion,
      currentBuild: currentBuild,
    );
  }
}

enum AppUpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  readyToInstall,
  error,
}

class AppUpdateState {
  const AppUpdateState({
    this.phase = AppUpdatePhase.idle,
    this.info,
    this.progress = 0.0,
    this.error,
    this.dismissedBuild,
    this.currentVersion = '1.0.0',
    this.currentBuild = 1,
  });

  final AppUpdatePhase phase;
  final AppUpdateInfo? info;
  final double progress;
  final String? error;
  final int? dismissedBuild;
  final String currentVersion;
  final int currentBuild;

  bool get hasAvailableUpdate => info != null && info!.hasUpdate;

  bool get shouldShowBanner {
    if (!hasAvailableUpdate) return false;
    if (info!.isRequired) return true;
    return dismissedBuild != info!.latestBuild;
  }

  AppUpdateState copyWith({
    AppUpdatePhase? phase,
    AppUpdateInfo? info,
    double? progress,
    String? error,
    bool clearError = false,
    int? dismissedBuild,
    String? currentVersion,
    int? currentBuild,
  }) {
    return AppUpdateState(
      phase: phase ?? this.phase,
      info: info ?? this.info,
      progress: progress ?? this.progress,
      error: clearError ? null : (error ?? this.error),
      dismissedBuild: dismissedBuild ?? this.dismissedBuild,
      currentVersion: currentVersion ?? this.currentVersion,
      currentBuild: currentBuild ?? this.currentBuild,
    );
  }
}

/// Handles checking GitHub `version.json`, downloading signed `.apk`,
/// validating SHA-256, and launching Android's Package Installer.
class AppUpdateService {
  AppUpdateService({
    http.Client? client,
    List<String>? manifestUrls,
  })  : _client = client ?? http.Client(),
        _manifestUrls = manifestUrls ?? kUpdateManifestUrls;

  final http.Client _client;
  final List<String> _manifestUrls;

  Future<(String version, int build)> readInstalledVersion() async {
    try {
      final pkg = await PackageInfo.fromPlatform();
      return (pkg.version, int.tryParse(pkg.buildNumber) ?? 1);
    } catch (_) {
      return ('1.0.0', 1);
    }
  }

  Future<AppUpdateInfo?> fetchUpdateInfo({
    required String currentVersion,
    required int currentBuild,
  }) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    for (final base in _manifestUrls) {
      try {
        final isContentsApi = base.contains('api.github.com/repos/');
        final uri = isContentsApi
            ? Uri.parse(base)
            : Uri.parse('$base${base.contains('?') ? '&' : '?'}t=$ts');
        final res = await _client
            .get(
              uri,
              headers: {
                'Accept': isContentsApi
                    ? 'application/vnd.github.raw+json'
                    : 'application/json',
              },
            )
            .timeout(const Duration(seconds: 15));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final decoded = jsonDecode(res.body);
          if (decoded is Map<String, dynamic>) {
            return AppUpdateInfo.fromJson(
              decoded,
              currentVersion: currentVersion,
              currentBuild: currentBuild,
            );
          }
        }
      } catch (_) {
        // Try next manifest URL cleanly.
      }
    }

    // Fallback to GitHub Releases REST API (fast + reliable even if raw/download redirects lag).
    try {
      final res = await _client
          .get(
            Uri.parse(kGithubLatestReleaseApiUrl),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode >= 200 && res.statusCode < 300) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          final tag = (decoded['tag_name'] ?? '').toString().trim();
          final version = tag.startsWith('v') || tag.startsWith('V')
              ? tag.substring(1)
              : tag;
          final assets = decoded['assets'] as List? ?? const [];
          String apkUrl = '';
          String versionJsonUrl = '';
          for (final item in assets) {
            if (item is! Map) continue;
            final name = (item['name'] ?? '').toString().toLowerCase();
            final url = (item['browser_download_url'] ?? '').toString().trim();
            if (name == 'version.json' && url.isNotEmpty) {
              versionJsonUrl = url;
            } else if (name.endsWith('.apk') && url.isNotEmpty) {
              apkUrl = url;
            }
          }
          if (versionJsonUrl.isNotEmpty) {
            try {
              final vRes = await _client
                  .get(Uri.parse(versionJsonUrl))
                  .timeout(const Duration(seconds: 12));
              if (vRes.statusCode >= 200 && vRes.statusCode < 300) {
                final vDecoded = jsonDecode(vRes.body);
                if (vDecoded is Map<String, dynamic>) {
                  return AppUpdateInfo.fromJson(
                    vDecoded,
                    currentVersion: currentVersion,
                    currentBuild: currentBuild,
                  );
                }
              }
            } catch (_) {}
          }
          if (version.isNotEmpty && apkUrl.isNotEmpty) {
            return AppUpdateInfo(
              latestVersion: version,
              latestBuild: AppUpdateInfo._compareSemver(version, currentVersion) > 0
                  ? currentBuild + 1
                  : currentBuild,
              minSupportedBuild: 1,
              forceUpdate: false,
              apkUrl: apkUrl,
              sha256: '',
              notes: (decoded['body'] ?? '').toString().trim(),
              currentVersion: currentVersion,
              currentBuild: currentBuild,
            );
          }
        }
      }
    } catch (_) {}

    return null;
  }

  Future<File> downloadAndVerifyApk(
    AppUpdateInfo info, {
    required void Function(double progress) onProgress,
    required void Function() onVerifying,
  }) async {
    final uri = Uri.tryParse(info.apkUrl);
    if (uri == null || uri.scheme != 'https') {
      throw Exception('Invalid APK download URL (HTTPS required).');
    }

    final tempDir = await getTemporaryDirectory();
    final apkFile = File('${tempDir.path}/smartforex-v${info.latestVersion}.apk');
    if (await apkFile.exists()) {
      await apkFile.delete();
    }

    final req = http.Request('GET', uri);
    final res = await _client.send(req).timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Download failed (HTTP ${res.statusCode}).');
    }

    final total = res.contentLength ?? 0;
    var received = 0;
    final sink = apkFile.openWrite();
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    onVerifying();
    if (info.sha256.isNotEmpty) {
      final digest = await sha256.bind(apkFile.openRead()).first;
      final actualHex = digest.toString().toLowerCase();
      if (actualHex != info.sha256.toLowerCase()) {
        try {
          await apkFile.delete();
        } catch (_) {}
        throw Exception(
          'Security check failed: APK checksum mismatch. Download canceled.',
        );
      }
    }
    return apkFile;
  }

  Future<void> launchInstaller(File apkFile) async {
    if (!kIsWeb && !Platform.isAndroid) {
      throw Exception('In-app APK installation is only supported on Android.');
    }
    final result = await OpenFilex.open(
      apkFile.path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type == ResultType.permissionDenied) {
      throw Exception(
        'Allow "Install unknown apps" for Smart Forex when prompted, then tap Install Update again.',
      );
    }
    if (result.type == ResultType.error ||
        result.type == ResultType.fileNotFound) {
      throw Exception(
        result.message.isNotEmpty
            ? result.message
            : 'Unable to open Android package installer.',
      );
    }
  }
}
