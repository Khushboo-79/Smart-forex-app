import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_backdrop.dart';
import '../../core/widgets/sf_brand_logo.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/providers/app_providers.dart';

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.icon,
    required this.accentColor,
    required this.highlights,
  });

  final String eyebrow;
  final String title;
  final String description;
  final IconData icon;
  final Color accentColor;
  final List<(String, String)> highlights;
}

/// Multi-page Dark Crystal onboarding walkthrough shown before Login.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageCtrl = PageController();
  int _currentPage = 0;

  static const _slides = [
    _OnboardingSlide(
      eyebrow: 'NATIVE TRADING TERMINAL',
      title: '56 global markets.\nBuilt for speed.',
      description:
          'Trade Forex, Gold, Oil, Indices, and Crypto on native candlestick charts with EMA-12 overlays, SL/TP lines, and real-time streaming prices.',
      icon: Icons.candlestick_chart_rounded,
      accentColor: SFColors.accentCyan,
      highlights: [
        ('28', 'Forex pairs'),
        ('6', 'Metals'),
        ('14', 'Energy & Indices'),
        ('8', 'Crypto'),
      ],
    ),
    _OnboardingSlide(
      eyebrow: 'DUAL-AI CARRY ENGINE',
      title: 'Two AIs.\nOne is paid to say no.',
      description:
          'Analyst AI tracks 8 central bank rates and macro reports every 3 hours. Risk Desk AI audits correlation and volatility before approving a trade.',
      icon: Icons.auto_awesome_rounded,
      accentColor: SFColors.actorAi,
      highlights: [
        ('8', 'Central banks'),
        ('3h', 'Carry cycle'),
        ('1.5x', 'TP / SL ratio'),
        ('4 max', 'AI trades'),
      ],
    ),
    _OnboardingSlide(
      eyebrow: 'AUTOMATED PROTECTIONS',
      title: 'Crash Shield &\nfull control.',
      description:
          'Pause AI anytime while keeping positions open, adjust 1x–20x leverage, cap your AI budget, and rely on VIX Crash Shield & 20% negative balance protection.',
      icon: Icons.verified_user_outlined,
      accentColor: SFColors.riskAmber,
      highlights: [
        ('VIX 35', 'Crash Shield'),
        ('20%', 'Balance guard'),
        ('1x–20x', 'Leverage'),
        ('0%', 'Commission'),
      ],
    ),
    _OnboardingSlide(
      eyebrow: 'PRACTICE TO LIVE USDT',
      title: 'Start risk-free.\nGo live anytime.',
      description:
          'Open a free account with Practice money first. When ready for real markets, fund via USDT (TRC-20) from \$100 manual or \$2,000 for AI trading.',
      icon: Icons.account_balance_wallet_outlined,
      accentColor: SFColors.good,
      highlights: [
        ('\$1,000+', 'Practice start'),
        ('\$100', 'Manual min'),
        ('\$2,000', 'AI trading min'),
        ('TRC-20', 'USDT rails'),
      ],
    ),
  ];

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  Future<void> _finishOnboarding() async {
    await ref.read(onboardingProvider.notifier).markCompleted();
    if (mounted) {
      context.go('/login');
    }
  }

  Future<void> _nextOrFinish() async {
    if (_currentPage < _slides.length - 1) {
      await _pageCtrl.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      await _finishOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _currentPage == _slides.length - 1;

    return Scaffold(
      body: SFBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
                child: Row(
                  children: [
                    const SFBrandLogo(iconSize: 26),
                    const Spacer(),
                    TextButton(
                      onPressed: _finishOnboarding,
                      child: const Text(
                        'Skip',
                        style: TextStyle(
                          color: SFColors.inkSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageCtrl,
                  itemCount: _slides.length,
                  onPageChanged: (idx) => setState(() => _currentPage = idx),
                  itemBuilder: (context, index) {
                    return _SlideBody(slide: _slides[index]);
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_slides.length, (i) {
                        final active = i == _currentPage;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          height: 7,
                          width: active ? 24 : 7,
                          decoration: BoxDecoration(
                            color: active
                                ? SFColors.accentCyan
                                : SFColors.hairline,
                            borderRadius: BorderRadius.circular(100),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 18),
                    SFGradientButton(
                      label: isLast ? 'Continue to Sign In' : 'Next',
                      icon: isLast
                          ? Icons.login_rounded
                          : Icons.arrow_forward_rounded,
                      onPressed: _nextOrFinish,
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

class _SlideBody extends StatelessWidget {
  const _SlideBody({required this.slide});

  final _OnboardingSlide slide;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SFGlassCard(
            radius: 22,
            borderColor: slide.accentColor.withValues(alpha: 0.35),
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: slide.accentColor.withValues(alpha: 0.14),
                    border: Border.all(
                      color: slide.accentColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Icon(
                    slide.icon,
                    size: 34,
                    color: slide.accentColor,
                  ),
                ),
                const SizedBox(height: 20),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: slide.highlights.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.35,
                  ),
                  itemBuilder: (context, i) {
                    final (val, label) = slide.highlights[i];
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: SFColors.bg.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: SFColors.glassBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            val,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SFTypography.numeric(
                              size: 15,
                              weight: FontWeight.w700,
                              color: slide.accentColor,
                            ),
                          ),
                          Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SFTypography.caption(),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            slide.eyebrow,
            style: SFTypography.eyebrow(color: slide.accentColor),
          ),
          const SizedBox(height: 8),
          Text(slide.title, style: SFTypography.h1()),
          const SizedBox(height: 12),
          Text(
            slide.description,
            style: SFTypography.body(color: SFColors.inkSecondary),
          ),
        ],
      ),
    );
  }
}
