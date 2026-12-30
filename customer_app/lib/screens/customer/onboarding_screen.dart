import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';

class _OnboardSlide {
  const _OnboardSlide({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final String body;
}

const List<_OnboardSlide> _slides = <_OnboardSlide>[
  _OnboardSlide(
    icon: Icons.local_fire_department_rounded,
    eyebrow: 'FRESH & LIVE',
    title: 'Authentic Pakistani dishes, live availability.',
    body: 'Browse charcoal BBQ, sizzling karahis, and fragrant biryanis with real-time prices and stock straight from the kitchen.',
  ),
  _OnboardSlide(
    icon: Icons.auto_awesome_rounded,
    eyebrow: 'BUDGET-AWARE AI',
    title: 'Order naturally with Orderyar AI Chef.',
    body: 'Just tell your AI food buddy what you crave and your budget — we’ll craft the tastiest match with real prices and instant alternatives!',
  ),
  _OnboardSlide(
    icon: Icons.verified_rounded,
    eyebrow: 'SAFE & TRACKED',
    title: 'You confirm first. Track every step.',
    body: 'No surprise orders—review your verified summary before approving, then follow status updates from Pending to Ready.',
  ),
];

/// Smooth 3-page onboarding carousel introducing Orderyar.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index < _slides.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _index == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: <Widget>[
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => context.go('/'),
                  child: const Text('Skip', style: TextStyle(color: AppTheme.muted)),
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _controller,
                  itemCount: _slides.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (_, i) {
                    final slide = _slides[i];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Container(
                          height: 120,
                          width: 120,
                          decoration: BoxDecoration(
                            color: AppTheme.saffronSoft,
                            borderRadius: BorderRadius.circular(36),
                          ),
                          child: Icon(slide.icon, size: 58, color: AppTheme.saffron),
                        ),
                        const SizedBox(height: 36),
                        Text(
                          slide.eyebrow,
                          style: const TextStyle(
                            color: AppTheme.saffron,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          slide.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.espresso,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          slide.body,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14.5,
                            color: AppTheme.muted,
                            height: 1.5,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List<Widget>.generate(
                  _slides.length,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    height: 8,
                    width: i == _index ? 26 : 8,
                    decoration: BoxDecoration(
                      color: i == _index ? AppTheme.saffron : AppTheme.sandBorder,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _next,
                  child: Text(isLast ? 'Get Started' : 'Continue'),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => context.push('/login'),
                child: const Text(
                  'Already have an account? Sign In',
                  style: TextStyle(color: AppTheme.espresso, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
