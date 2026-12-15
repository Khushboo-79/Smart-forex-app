import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_backdrop.dart';
import '../../core/widgets/sf_brand_logo.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/providers/app_providers.dart';
import '../updates/app_update_sheet.dart';

/// Sign in screen matching `/login` on smartforex.online (Email + Password, no OAuth/CAPTCHA).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _loading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref
          .read(authProvider.notifier)
          .signIn(_emailCtrl.text.trim(), _passCtrl.text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateState = ref.watch(appUpdateProvider);
    return Scaffold(
      appBar: AppBar(title: const SFBrandLogo(iconSize: 26)),
      body: SFBackdrop(
        child: Column(
          children: [
            if (updateState.shouldShowBanner)
              Material(
                color: SFColors.good.withValues(alpha: 0.16),
                child: InkWell(
                  onTap: () => openAppUpdateSheet(context),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: SFColors.good.withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.system_update_rounded,
                          size: 16,
                          color: SFColors.good,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Update v${updateState.info!.latestVersion} available · Tap to download & install',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: SFColors.good,
                            ),
                          ),
                        ),
                        if (!updateState.info!.isRequired)
                          IconButton(
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 24,
                              minHeight: 24,
                            ),
                            onPressed: () => ref
                                .read(appUpdateProvider.notifier)
                                .dismissCurrentBanner(),
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: SFColors.good,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight:
                          (constraints.maxHeight - 40).clamp(0.0, double.infinity),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('WELCOME BACK', style: SFTypography.eyebrow()),
                            const SizedBox(height: 6),
                            Text('Sign in to your account.',
                                style: SFTypography.h1()),
                            const SizedBox(height: 20),
                            SFGlassCard(
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    TextFormField(
                                      controller: _emailCtrl,
                                      keyboardType: TextInputType.emailAddress,
                                      decoration: const InputDecoration(
                                        labelText: 'Email',
                                        hintText: 'you@example.com',
                                      ),
                                      validator: (v) =>
                                          (v == null || !v.contains('@'))
                                              ? 'Enter a valid email'
                                              : null,
                                    ),
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      controller: _passCtrl,
                                      obscureText: _obscure,
                                      decoration: InputDecoration(
                                        labelText: 'Password',
                                        hintText: 'Your password',
                                        suffixIcon: IconButton(
                                          onPressed: () =>
                                              setState(() => _obscure = !_obscure),
                                          icon: Icon(
                                            _obscure
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                            size: 20,
                                          ),
                                        ),
                                      ),
                                      validator: (v) =>
                                          (v == null || v.isEmpty)
                                              ? 'Password required'
                                              : null,
                                    ),
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                        onPressed: () => context.push('/forgot'),
                                        child: const Text(
                                            'Forgot your password?'),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    SFGradientButton(
                                      label: 'Sign in',
                                      loading: _loading,
                                      onPressed: _submit,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Center(
                              child: TextButton(
                                onPressed: () => context.push('/register'),
                                child: const Text(
                                    "Don't have an account? Open account"),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Registration screen matching `/register` + side "You get" card.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _mobileCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref.read(authProvider.notifier).register(
            name: _nameCtrl.text.trim(),
            email: _emailCtrl.text.trim(),
            mobile: _mobileCtrl.text.trim().isEmpty
                ? null
                : _mobileCtrl.text.trim(),
            password: _passCtrl.text,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account opened with \$1,000+ Practice balance.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const SFBrandLogo(iconSize: 26)),
      body: SFBackdrop(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('OPEN ACCOUNT', style: SFTypography.eyebrow()),
              const SizedBox(height: 6),
              Text('Free to open.\nNo card needed.', style: SFTypography.h1()),
              const SizedBox(height: 16),
              SFGlassCard(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Name',
                          hintText: 'John Smith',
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Name required' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          hintText: 'you@example.com',
                        ),
                        validator: (v) =>
                            (v == null || !v.contains('@')) ? 'Valid email required' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _mobileCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'Mobile (optional)',
                          hintText: '+971 50 123 4567',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Password',
                          hintText: 'Choose a strong one',
                        ),
                        validator: (v) => (v == null || v.length < 6)
                            ? 'Use at least 6 characters'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        "You start with practice money. Deposit from \$100 when you're ready to trade for real — \$2,000 for AI trading.",
                        style: SFTypography.caption(color: SFColors.inkSecondary),
                      ),
                      const SizedBox(height: 16),
                      SFGradientButton(
                        label: 'Open free account',
                        loading: _loading,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('Already have an account? Sign in'),
                ),
              ),
              const SizedBox(height: 12),
              SFGlassCard(
                borderColor: SFColors.good.withValues(alpha: 0.28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('YOU GET',
                        style: SFTypography.eyebrow(color: SFColors.good)),
                    const SizedBox(height: 10),
                    const _BenefitRow('Instant \$1,000+ Practice account'),
                    const _BenefitRow('56 global markets & native charts'),
                    const _BenefitRow('Dual-AI Analyst & Risk Desk controls'),
                    const _BenefitRow('Negative-balance protection (20% guard)'),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, size: 16, color: SFColors.good),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text, style: SFTypography.body(color: SFColors.ink))),
        ],
      ),
    );
  }
}

/// Forgot password screen matching `/forgot` (30-minute single-use email link).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _emailCtrl = TextEditingController();
  bool _sent = false;
  bool _loading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_emailCtrl.text.contains('@')) return;
    setState(() => _loading = true);
    await ref
        .read(smartForexRepositoryProvider)
        .requestPasswordReset(_emailCtrl.text.trim());
    if (mounted) {
      setState(() {
        _loading = false;
        _sent = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const SFBrandLogo(iconSize: 26)),
      body: SFBackdrop(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('PASSWORD RESET', style: SFTypography.eyebrow()),
              const SizedBox(height: 6),
              Text('Forgot your password?', style: SFTypography.h1()),
              const SizedBox(height: 8),
              Text(
                'We will send a single-use reset link that expires in 30 minutes.',
                style: SFTypography.body(),
              ),
              const SizedBox(height: 20),
              SFGlassCard(
                child: Column(
                  children: [
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        hintText: 'you@example.com',
                      ),
                    ),
                    const SizedBox(height: 16),
                    SFGradientButton(
                      label: _sent ? 'Reset link sent' : 'Send the link',
                      loading: _loading,
                      onPressed: _sent ? null : _send,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// Signup email verification screen (`POST /api/signup/verify` & `/resend`).
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _codeCtrl = TextEditingController();
  bool _verifying = false;
  bool _resending = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim();
    if (code.length < 4) {
      setState(() => _error = 'Enter the verification code sent to your email.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).verifySignupCode(code);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Email verified! Welcome to SmartForex.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _verifying = false;
          _error = e.toString();
        });
      }
    }
  }

  Future<void> _resend() async {
    setState(() {
      _resending = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).resendSignupCode();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verification code resent.')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    return Scaffold(
      appBar: AppBar(title: const SFBrandLogo(iconSize: 26)),
      body: SFBackdrop(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('VERIFY YOUR EMAIL', style: SFTypography.eyebrow()),
              const SizedBox(height: 6),
              Text('Enter your code.', style: SFTypography.h1()),
              const SizedBox(height: 8),
              Text(
                'We sent a verification code to ${user?.email ?? 'your email'}. Enter it below to unlock trading.',
                style: SFTypography.body(),
              ),
              const SizedBox(height: 20),
              SFGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_error != null) ...[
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
                          _error!,
                          style: SFTypography.caption(color: SFColors.critical),
                        ),
                      ),
                    ],
                    TextField(
                      controller: _codeCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Verification Code',
                        hintText: '123456',
                      ),
                    ),
                    const SizedBox(height: 14),
                    SFGradientButton(
                      label: 'Verify Email',
                      loading: _verifying,
                      onPressed: _submit,
                    ),
                    const SizedBox(height: 10),
                    SFGhostButton(
                      label: _resending ? 'Sending...' : 'Resend verification code',
                      icon: Icons.mark_email_read_outlined,
                      expand: true,
                      onPressed: _resending ? null : _resend,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => context.push('/contact'),
                      child: const Text('Need help? Contact support'),
                    ),
                    TextButton(
                      onPressed: () async {
                        await ref.read(authProvider.notifier).signOut();
                        if (context.mounted) context.go('/login');
                      },
                      child: const Text(
                        'Sign out',
                        style: TextStyle(color: SFColors.critical),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Biometric App Lock gate displayed when restoring an existing session with
/// biometric lock enabled in Account settings.
class BiometricUnlockScreen extends ConsumerStatefulWidget {
  const BiometricUnlockScreen({super.key});

  @override
  ConsumerState<BiometricUnlockScreen> createState() =>
      _BiometricUnlockScreenState();
}

class _BiometricUnlockScreenState extends ConsumerState<BiometricUnlockScreen> {
  bool _checking = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _prompt());
  }

  Future<void> _prompt() async {
    setState(() {
      _checking = true;
      _status = null;
    });
    final ok = await ref
        .read(biometricLockProvider.notifier)
        .unlockWithBiometrics();
    if (mounted && !ok) {
      setState(() {
        _checking = false;
        _status = 'Biometric check canceled or unavailable. Try again or sign in with password.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    return Scaffold(
      appBar: AppBar(title: const SFBrandLogo(iconSize: 26)),
      body: SFBackdrop(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: SFColors.primaryButtonGradient,
                ),
                child: const Icon(
                  Icons.fingerprint_rounded,
                  size: 38,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 18),
              Text('Account Locked', style: SFTypography.h1()),
              const SizedBox(height: 6),
              Text(
                user?.email ?? 'Verify your identity to continue',
                style: SFTypography.body(),
                textAlign: TextAlign.center,
              ),
              if (_status != null) ...[
                const SizedBox(height: 12),
                Text(
                  _status!,
                  style: SFTypography.caption(color: SFColors.riskAmber),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 22),
              SFGradientButton(
                label: 'Unlock with Biometrics',
                icon: Icons.fingerprint_rounded,
                loading: _checking,
                onPressed: _prompt,
              ),
              const SizedBox(height: 12),
              SFGhostButton(
                label: 'Sign in with password',
                expand: true,
                onPressed: () async {
                  await ref.read(authProvider.notifier).signOut();
                  if (context.mounted) context.go('/login');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
