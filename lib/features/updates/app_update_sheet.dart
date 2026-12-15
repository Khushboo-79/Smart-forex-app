import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/providers/app_providers.dart';
import '../../data/services/app_update_service.dart';

/// Opens the Dark Crystal in-app update sheet showing changelog, progress, and installer launch.
void openAppUpdateSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: SFColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _AppUpdateSheet(),
  );
}

class _AppUpdateSheet extends ConsumerWidget {
  const _AppUpdateSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appUpdateProvider);
    final info = state.info;
    final notifier = ref.read(appUpdateProvider.notifier);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          16,
          18,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('App Update', style: SFTypography.h2()),
                  ),
                  SFBatchPill(
                    label: 'v${state.currentVersion}+${state.currentBuild}',
                    color: SFColors.inkSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (state.phase == AppUpdatePhase.checking) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text('Checking GitHub Releases for updates...'),
                      ),
                    ],
                  ),
                ),
              ] else if (info != null && info.hasUpdate) ...[
                SFGlassCard(
                  radius: 16,
                  borderColor: SFColors.accentCyan.withValues(alpha: 0.4),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          SFBatchPill(
                            label:
                                'NEW VERSION v${info.latestVersion}+${info.latestBuild}',
                            color: SFColors.good,
                          ),
                          if (info.isRequired)
                            const SFBatchPill(
                              label: 'REQUIRED',
                              color: SFColors.riskAmber,
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        info.notes.isNotEmpty
                            ? info.notes
                            : 'Includes performance improvements and trading updates.',
                        style: SFTypography.body(color: SFColors.ink),
                      ),
                      if (info.sha256.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Verified automatically with SHA-256 checksum before install.',
                          style: SFTypography.caption(color: SFColors.muted),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (state.error != null) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: SFColors.critical.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: SFColors.critical.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      state.error!,
                      style: SFTypography.caption(color: SFColors.critical),
                    ),
                  ),
                ],
                if (state.phase == AppUpdatePhase.downloading) ...[
                  Text(
                    'Downloading update... ${(state.progress * 100).toStringAsFixed(0)}%',
                    style: SFTypography.caption(color: SFColors.accentCyan),
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: LinearProgressIndicator(
                      value: state.progress > 0 ? state.progress : null,
                      minHeight: 8,
                      backgroundColor: SFColors.hairline,
                      valueColor: const AlwaysStoppedAnimation(
                        SFColors.accentCyan,
                      ),
                    ),
                  ),
                ] else if (state.phase == AppUpdatePhase.verifying) ...[
                  const Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 10),
                      Text('Verifying SHA-256 signature...'),
                    ],
                  ),
                ] else ...[
                  SFGradientButton(
                    label: state.phase == AppUpdatePhase.readyToInstall
                        ? 'Install Update'
                        : 'Download & Install Update',
                    icon: Icons.system_update_rounded,
                    onPressed: () => notifier.downloadAndInstall(),
                  ),
                  if (!info.isRequired) ...[
                    const SizedBox(height: 10),
                    SFGhostButton(
                      label: 'Later',
                      expand: true,
                      onPressed: () {
                        notifier.dismissCurrentBanner();
                        Navigator.pop(context);
                      },
                    ),
                  ],
                ],
              ] else ...[
                SFGlassCard(
                  radius: 16,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SFBatchPill(
                        label: state.phase == AppUpdatePhase.error
                            ? 'CHECK FAILED'
                            : 'UP TO DATE',
                        color: state.phase == AppUpdatePhase.error
                            ? SFColors.riskAmber
                            : SFColors.good,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        state.error != null
                            ? state.error!
                            : 'Smart Forex v${state.currentVersion}+${state.currentBuild} is the latest available build.',
                        style: SFTypography.body(color: SFColors.inkSecondary),
                      ),
                      if (Platform.isAndroid) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Checks GitHub Releases ($kGithubOwner/$kGithubRepo) automatically when opened.',
                          style: SFTypography.caption(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SFGhostButton(
                  label: state.phase == AppUpdatePhase.error
                      ? 'Try Again'
                      : 'Check Again',
                  icon: Icons.refresh_rounded,
                  expand: true,
                  onPressed: () => notifier.checkForUpdates(manual: true),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
