import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_backdrop.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/providers/app_providers.dart';
import '../updates/app_update_sheet.dart';

/// Account, Profile, Security & Notification Settings screen matching `/api/account/*`.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  final _currPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  final _newEmailCtrl = TextEditingController();
  final _emailPassCtrl = TextEditingController();
  final _emailCodeCtrl = TextEditingController();

  bool _savingProfile = false;
  bool _savingPassword = false;
  bool _savingEmail = false;
  bool _savingNotify = false;
  bool _savingPush = false;
  bool _savingBio = false;
  bool _obscureCurr = true;
  bool _obscureNew = true;
  String? _pendingEmail;
  bool _syncedInitial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadProfile();
    });
  }

  Future<void> _loadProfile() async {
    await ref.read(pushNotificationsEnabledProvider.notifier).load();
    final user = ref.read(authProvider);
    if (user != null) {
      _nameCtrl.text = user.name;
      _phoneCtrl.text = user.mobile ?? '';
    }
    try {
      await ref.read(authProvider.notifier).refreshProfile();
      final fresh = ref.read(authProvider);
      if (mounted && fresh != null) {
        _nameCtrl.text = fresh.name;
        _phoneCtrl.text = fresh.mobile ?? '';
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _currPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    _newEmailCtrl.dispose();
    _emailPassCtrl.dispose();
    _emailCodeCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _saveProfile() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _toast('Enter your name.');
      return;
    }
    setState(() => _savingProfile = true);
    try {
      await ref
          .read(authProvider.notifier)
          .updateProfile(name: name, phone: _phoneCtrl.text.trim());
      _toast('Profile saved.');
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _updatePassword() async {
    final curr = _currPassCtrl.text;
    final next = _newPassCtrl.text;
    final confirm = _confirmPassCtrl.text;
    if (curr.isEmpty || next.isEmpty) {
      _toast('Enter your current and new password.');
      return;
    }
    if (next != confirm) {
      _toast('New password confirmation does not match.');
      return;
    }
    setState(() => _savingPassword = true);
    try {
      await ref
          .read(smartForexRepositoryProvider)
          .changePassword(currentPassword: curr, newPassword: next);
      _currPassCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();
      _toast('Password updated.');
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  Future<void> _requestEmailChange() async {
    final nextEmail = _newEmailCtrl.text.trim();
    final pass = _emailPassCtrl.text;
    if (!nextEmail.contains('@') || pass.isEmpty) {
      _toast('Enter the new email and your current password.');
      return;
    }
    setState(() => _savingEmail = true);
    try {
      final pending = await ref
          .read(smartForexRepositoryProvider)
          .requestEmailChange(newEmail: nextEmail, currentPassword: pass);
      if (mounted) {
        setState(() => _pendingEmail = pending);
      }
      _toast('Verification code sent to $pending.');
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _savingEmail = false);
    }
  }

  Future<void> _confirmEmailChange() async {
    final code = _emailCodeCtrl.text.trim();
    if (code.isEmpty) {
      _toast('Enter the 6-digit code sent to $_pendingEmail.');
      return;
    }
    setState(() => _savingEmail = true);
    try {
      final confirmed = await ref
          .read(smartForexRepositoryProvider)
          .confirmEmailChange(code: code);
      await ref.read(authProvider.notifier).setEmail(confirmed);
      if (mounted) {
        setState(() {
          _pendingEmail = null;
          _newEmailCtrl.clear();
          _emailPassCtrl.clear();
          _emailCodeCtrl.clear();
        });
      }
      _toast('Email address updated to $confirmed.');
    } catch (e) {
      _toast(e.toString());
    } finally {
      if (mounted) setState(() => _savingEmail = false);
    }
  }

  String _formatMemberSince(DateTime? d) {
    if (d == null) return 'Active member';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return 'Joined ${months[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    final account = ref.watch(liveAccountSummaryProvider).asData?.value;
    final bio = ref.watch(biometricLockProvider);
    final pushEnabled = ref.watch(pushNotificationsEnabledProvider);
    final updateState = ref.watch(appUpdateProvider);

    if (!_syncedInitial && user != null) {
      _syncedInitial = true;
      if (_nameCtrl.text.isEmpty) _nameCtrl.text = user.name;
      if (_phoneCtrl.text.isEmpty && user.mobile != null) {
        _phoneCtrl.text = user.mobile!;
      }
    }

    final displayName = (user?.name ?? '').trim().isNotEmpty
        ? user!.name.trim()
        : 'Trader';
    final initials = displayName
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: SFBackdrop(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            SFGlassCard(
              borderColor: SFColors.accent.withValues(alpha: 0.35),
              child: Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: SFColors.primaryButtonGradient,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initials.isEmpty ? 'SF' : initials,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(displayName, style: SFTypography.h3()),
                        const SizedBox(height: 2),
                        Text(
                          user?.email ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SFTypography.caption(
                            color: SFColors.inkSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            SFBatchPill(
                              label: (user?.emailVerified ?? false)
                                  ? 'VERIFIED'
                                  : 'UNVERIFIED',
                              color: (user?.emailVerified ?? false)
                                  ? SFColors.good
                                  : SFColors.riskAmber,
                            ),
                            SFBatchPill(
                              label: account?.mode.label.toUpperCase() ??
                                  'PRACTICE',
                              color: SFColors.accentCyan,
                            ),
                            SFBatchPill(
                              label: _formatMemberSince(user?.memberSince),
                              color: SFColors.muted,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PROFILE DETAILS', style: SFTypography.eyebrow()),
                  const SizedBox(height: 12),
                  _LabeledInput(
                    label: 'Full Name',
                    controller: _nameCtrl,
                    hintText: 'Your name',
                  ),
                  const SizedBox(height: 14),
                  _LabeledInput(
                    label: 'Mobile Number',
                    controller: _phoneCtrl,
                    hintText: '+971 50 123 4567',
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: 16),
                  SFGradientButton(
                    label: 'Save Profile',
                    loading: _savingProfile,
                    onPressed: _saveProfile,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('EMAIL ADDRESS', style: SFTypography.eyebrow()),
                  const SizedBox(height: 6),
                  Text(
                    'Current: ${user?.email ?? ''}',
                    style: SFTypography.body(color: SFColors.ink),
                  ),
                  const SizedBox(height: 14),
                  if (_pendingEmail == null) ...[
                    _LabeledInput(
                      label: 'New Email Address',
                      controller: _newEmailCtrl,
                      hintText: 'new@example.com',
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 14),
                    _LabeledInput(
                      label: 'Current Password',
                      controller: _emailPassCtrl,
                      hintText: 'Enter your current password',
                      obscureText: true,
                    ),
                    const SizedBox(height: 16),
                    SFGhostButton(
                      label: _savingEmail
                          ? 'Sending Code...'
                          : 'Send Verification Code',
                      icon: Icons.mark_email_read_outlined,
                      expand: true,
                      onPressed: _savingEmail ? null : _requestEmailChange,
                    ),
                  ] else ...[
                    Text(
                      'Enter the 6-digit code sent to $_pendingEmail:',
                      style: SFTypography.caption(color: SFColors.accentCyan),
                    ),
                    const SizedBox(height: 12),
                    _LabeledInput(
                      label: '6-Digit Verification Code',
                      controller: _emailCodeCtrl,
                      hintText: '123456',
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: SFGradientButton(
                            label: 'Confirm Email',
                            loading: _savingEmail,
                            onPressed: _confirmEmailChange,
                          ),
                        ),
                        const SizedBox(width: 10),
                        SFGhostButton(
                          label: 'Cancel',
                          onPressed: () => setState(() => _pendingEmail = null),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PASSWORD & SECURITY', style: SFTypography.eyebrow()),
                  const SizedBox(height: 12),
                  _LabeledInput(
                    label: 'Current Password',
                    controller: _currPassCtrl,
                    hintText: 'Enter current password',
                    obscureText: _obscureCurr,
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureCurr = !_obscureCurr),
                      icon: Icon(
                        _obscureCurr
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _LabeledInput(
                    label: 'New Password (10+ characters)',
                    controller: _newPassCtrl,
                    hintText: 'Choose a strong password',
                    obscureText: _obscureNew,
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureNew = !_obscureNew),
                      icon: Icon(
                        _obscureNew
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _LabeledInput(
                    label: 'Confirm New Password',
                    controller: _confirmPassCtrl,
                    hintText: 'Re-enter new password',
                    obscureText: _obscureNew,
                  ),
                  const SizedBox(height: 16),
                  SFGhostButton(
                    label:
                        _savingPassword ? 'Updating...' : 'Update Password',
                    icon: Icons.lock_outline_rounded,
                    expand: true,
                    onPressed: _savingPassword ? null : _updatePassword,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('NOTIFICATIONS', style: SFTypography.eyebrow()),
                  const SizedBox(height: 6),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Trade activity emails',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Receive emails when trades open or close. Margin close-out notices are always sent.',
                      style: SFTypography.caption(),
                    ),
                    value: user?.tradeEmails ?? true,
                    onChanged: _savingNotify
                        ? null
                        : (v) async {
                            setState(() => _savingNotify = true);
                            try {
                              await ref
                                  .read(authProvider.notifier)
                                  .setTradeEmails(v);
                              _toast(
                                v
                                    ? 'Trade activity emails enabled.'
                                    : 'Trade activity emails paused.',
                              );
                            } catch (e) {
                              _toast(e.toString());
                            } finally {
                              if (mounted) {
                                setState(() => _savingNotify = false);
                              }
                            }
                          },
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Push notifications',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Receive instant phone alerts for trades, deposits, withdrawals, and risk events.\n${ref.read(pushNotificationServiceProvider).diagnosticSummary}',
                      style: SFTypography.caption(),
                    ),
                    value: pushEnabled,
                    onChanged: _savingPush
                        ? null
                        : (v) async {
                            setState(() => _savingPush = true);
                            try {
                              await ref
                                  .read(
                                    pushNotificationsEnabledProvider.notifier,
                                  )
                                  .setEnabled(v);
                              _toast(
                                v
                                    ? 'Push notifications enabled.'
                                    : 'Push notifications turned off on this device.',
                              );
                            } catch (e) {
                              _toast(e.toString());
                            } finally {
                              if (mounted) {
                                setState(() => _savingPush = false);
                              }
                            }
                          },
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Biometric app lock',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Require Fingerprint or Face ID when reopening your saved session.',
                      style: SFTypography.caption(),
                    ),
                    value: bio.enabled,
                    onChanged: _savingBio
                        ? null
                        : (v) async {
                            setState(() => _savingBio = true);
                            try {
                              final updated = await ref
                                  .read(biometricLockProvider.notifier)
                                  .setEnabled(v);
                              _toast(
                                updated
                                    ? 'Biometric app lock enabled.'
                                    : 'Biometric app lock turned off.',
                              );
                            } catch (e) {
                              _toast(e.toString());
                            } finally {
                              if (mounted) setState(() => _savingBio = false);
                            }
                          },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SFGlassCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  _AccountMenuTile(
                    Icons.explore_outlined,
                    'View onboarding tour',
                    () => context.go('/onboarding'),
                  ),
                  const Divider(height: 1),
                  _AccountMenuTile(
                    Icons.system_update_rounded,
                    'Check for app updates',
                    () {
                      ref
                          .read(appUpdateProvider.notifier)
                          .checkForUpdates(manual: true);
                      openAppUpdateSheet(context);
                    },
                    subtitle:
                        'v${updateState.currentVersion} (${updateState.currentBuild}) · Session: ${ref.read(smartForexRepositoryProvider).sessionDiagnostic}',
                  ),
                  const Divider(height: 1),
                  _AccountMenuTile(
                    Icons.menu_book_rounded,
                    'How SmartForex works',
                    () => context.push('/guide'),
                  ),
                  const Divider(height: 1),
                  _AccountMenuTile(
                    Icons.business_rounded,
                    'About SmartForex (DIFC)',
                    () => context.push('/about'),
                  ),
                  const Divider(height: 1),
                  _AccountMenuTile(
                    Icons.support_agent_rounded,
                    'Contact support',
                    () => context.push('/contact'),
                  ),
                  const Divider(height: 1),
                  _AccountMenuTile(
                    Icons.privacy_tip_outlined,
                    'Privacy policy',
                    () => context.push('/privacy'),
                  ),
                  const Divider(height: 1),
                  _AccountMenuTile(
                    Icons.logout_rounded,
                    'Sign out',
                    () async {
                      await ref.read(authProvider.notifier).signOut();
                      if (context.mounted) context.go('/login');
                    },
                    color: SFColors.critical,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledInput extends StatelessWidget {
  const _LabeledInput({
    required this.label,
    required this.controller,
    this.hintText,
    this.keyboardType,
    this.obscureText = false,
    this.suffixIcon,
  });

  final String label;
  final TextEditingController controller;
  final String? hintText;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Widget? suffixIcon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: SFTypography.caption(color: SFColors.inkSecondary).copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          obscureText: obscureText,
          decoration: InputDecoration(
            hintText: hintText,
            suffixIcon: suffixIcon,
          ),
        ),
      ],
    );
  }
}

class _AccountMenuTile extends StatelessWidget {
  const _AccountMenuTile(
    this.icon,
    this.title,
    this.onTap, {
    this.subtitle,
    this.color = SFColors.ink,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final String? subtitle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, size: 20, color: color),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
      subtitle: subtitle != null
          ? Text(subtitle!, style: SFTypography.caption())
          : null,
      trailing: const Icon(Icons.chevron_right_rounded, color: SFColors.muted),
      onTap: onTap,
    );
  }
}
