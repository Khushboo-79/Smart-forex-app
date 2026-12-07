import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/sf_colors.dart';
import '../../core/theme/sf_typography.dart';
import '../../core/widgets/sf_backdrop.dart';
import '../../core/widgets/sf_glass_card.dart';
import '../../data/providers/app_providers.dart';

/// `/guide` — How SmartForex works + plain-English glossary.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static const _glossary = [
    ('Balance', 'Cash settled in your account from deposits and closed trades.'),
    ('Equity', 'Balance plus or minus your live open P/L.'),
    ('Open P/L', 'Unrealized profit or loss across currently open positions.'),
    ('Closed P/L', 'Realized profit or loss from settled trades.'),
    ('Lots', 'Position size unit (0.01 micro lot minimum up to 50.0 lots).'),
    ('Pips', 'Standard price increment used to measure spreads, SL, and TP.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('How SmartForex works')),
      body: SFBackdrop(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DUAL-AI CARRY MODEL', style: SFTypography.eyebrow()),
                  const SizedBox(height: 6),
                  Text(
                    'Analyst AI scans 8 central bank rates, 7 major pairs, gold, oil, indices, and Bitcoin every 3 hours. Risk Desk AI audits every proposed reason and sizes or rejects trades based on correlation and VIX fear level.',
                    style: SFTypography.body(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DASHBOARD GLOSSARY', style: SFTypography.eyebrow()),
                  const SizedBox(height: 10),
                  ..._glossary.map(
                    (g) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 94,
                            child: Text(g.$1,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: SFColors.accentCyan,
                                    fontSize: 13)),
                          ),
                          Expanded(
                              child: Text(g.$2, style: SFTypography.body())),
                        ],
                      ),
                    ),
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

/// `/about` — SmartForex Inc. DIFC / DFSA company & principal counterparty model.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About SmartForex')),
      body: SFBackdrop(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('WHO YOU ARE DEALING WITH',
                      style: SFTypography.eyebrow()),
                  const SizedBox(height: 8),
                  Text('SmartForex Inc.', style: SFTypography.h2()),
                  const SizedBox(height: 6),
                  Text(
                    'Established in the Dubai International Financial Centre (DIFC), supervised by the Dubai Financial Services Authority (DFSA).',
                    style: SFTypography.body(),
                  ),
                  const SizedBox(height: 14),
                  Text('HOW YOUR TRADES WORK', style: SFTypography.eyebrow()),
                  const SizedBox(height: 6),
                  Text(
                    'SmartForex acts as principal counterparty taking the other side of trades at live market prices—allowing \$0 commission, \$0 monthly fee, and \$0 subscription.',
                    style: SFTypography.body(),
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

/// `/contact` — Categorized support form wired to `POST /api/contact`.
class ContactScreen extends ConsumerStatefulWidget {
  const ContactScreen({super.key});

  @override
  ConsumerState<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends ConsumerState<ContactScreen> {
  // Exact mapping from UI label -> backend `CONTACT_SUBJECTS` value.
  static const _topics = <(String label, String subject)>[
    ('General question', 'General'),
    ('Deposits or withdrawals', 'Billing'),
    ('Something is broken', 'Technical'),
    ('My data — access or deletion', 'Data request'),
    ('A complaint', 'Complaint'),
  ];

  late String _selectedSubject = _topics.first.$2;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _msgCtrl = TextEditingController();
  bool _submitting = false;
  bool _prefilled = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final msg = _msgCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter your name.');
      return;
    }
    if (!email.contains('@')) {
      setState(() => _error = 'Please enter a valid email address.');
      return;
    }
    if (msg.length < 10) {
      setState(() => _error = 'Please write at least 10 characters so we can help.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(smartForexRepositoryProvider).submitContactMessage(
            name: name,
            email: email,
            subject: _selectedSubject,
            message: msg,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Message sent. Expect a reply within 1–3 business days.',
            ),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider);
    if (!_prefilled && user != null) {
      _prefilled = true;
      if (_nameCtrl.text.isEmpty && user.name.isNotEmpty) {
        _nameCtrl.text = user.name;
      }
      if (_emailCtrl.text.isEmpty && user.email.isNotEmpty) {
        _emailCtrl.text = user.email;
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Contact us')),
      body: SFBackdrop(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SEND A MESSAGE', style: SFTypography.eyebrow()),
                  const SizedBox(height: 12),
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
                    controller: _nameCtrl,
                    decoration: const InputDecoration(labelText: 'Your name'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedSubject,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'What is it about?'),
                    items: _topics
                        .map((t) => DropdownMenuItem(
                              value: t.$2,
                              child: Text(
                                t.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedSubject = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _msgCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Message'),
                  ),
                  const SizedBox(height: 14),
                  SFGradientButton(
                    label: 'Send message',
                    loading: _submitting,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('WHAT TO EXPECT', style: SFTypography.eyebrow()),
                  const SizedBox(height: 6),
                  Text(
                    '1 business day for deposit/withdrawal inquiries · up to 3 business days for general questions. Direct email: hello@smartforex.online',
                    style: SFTypography.body(),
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

/// `/privacy` — Privacy commitments matching smartforex.online/privacy.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy policy')),
      body: SFBackdrop(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SFGlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DATA & SECURITY', style: SFTypography.eyebrow()),
                  const SizedBox(height: 8),
                  Text(
                    '• Zero third-party analytics, trackers, or external font CDNs.\n'
                    '• Passwords hashed with scrypt + unique salt.\n'
                    '• AI analysis runs on AWS Europe without training models on your personal data.\n'
                    '• USDT TRC-20 deposits and withdrawals are recorded on the public Tron blockchain.',
                    style: SFTypography.body(),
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
