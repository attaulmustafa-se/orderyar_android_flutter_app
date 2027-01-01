import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';

/// Refined, warm editorial Bistro Splash Screen with clean typography and subtle loading bar.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeIn;
  late final Animation<double> _scaleIn;
  late final Animation<double> _textFade;
  late final Animation<double> _progress;
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    _fadeIn = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.38, curve: Curves.easeOut),
    );
    _scaleIn = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic),
      ),
    );
    _textFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.28, 0.65, curve: Curves.easeOut),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.12, 1.0, curve: Curves.easeInOutCubic),
    );
    _controller.forward();
    _navTimer = Timer(const Duration(milliseconds: 2100), _navigateNext);
  }

  Future<void> _navigateNext() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    int waited = 0;
    while (!auth.initialized && waited < 4000) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      waited += 100;
      if (!mounted) return;
    }
    if (auth.isAuthenticated) {
      context.go('/');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final seenOnboarding = prefs.getBool('orderyar_seen_onboarding') ?? false;
    if (!mounted) return;
    if (seenOnboarding) {
      context.go('/login');
    } else {
      await prefs.setBool('orderyar_seen_onboarding', true);
      if (mounted) context.go('/onboarding');
    }
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppTheme.cream,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppTheme.cream,
        body: SafeArea(
          child: Stack(
            children: <Widget>[
              // Subtle refined editorial double corner rule & warm expanding crest halo (zero neon)
              Positioned.fill(
                child: IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: AppTheme.saffron.withValues(alpha: 0.16),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: AnimatedBuilder(
                  animation: _progress,
                  builder: (_, _) {
                    final rScale = 0.72 + (_progress.value * 0.65);
                    final rAlpha = (1.0 - _progress.value) * 0.18;
                    return Transform.scale(
                      scale: rScale,
                      child: Container(
                        width: 240,
                        height: 240,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppTheme.amberWarm.withValues(alpha: rAlpha.clamp(0.0, 0.2)),
                            width: 1.4,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      FadeTransition(
                        opacity: _fadeIn,
                        child: ScaleTransition(
                          scale: _scaleIn,
                          child: Container(
                            height: 118,
                            width: 118,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.saffron,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppTheme.amberWarm,
                                width: 2.0,
                              ),
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: AppTheme.espresso.withValues(alpha: 0.14),
                                  blurRadius: 24,
                                  offset: const Offset(0, 12),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.asset(
                                'assets/images/orderyar_logo.png',
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      FadeTransition(
                        opacity: _textFade,
                        child: Column(
                          children: <Widget>[
                            const Text(
                              'ORDERYAR',
                              style: TextStyle(
                                color: AppTheme.saffron,
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 4.5,
                                height: 1.1,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              height: 1.5,
                              width: 48,
                              color: AppTheme.amberWarm,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Crafted Fresh · Served Effortlessly',
                              style: TextStyle(
                                color: AppTheme.muted,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 50,
                child: FadeTransition(
                  opacity: _textFade,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(
                        width: 176,
                        height: 3.5,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: Stack(
                            children: <Widget>[
                              Container(color: AppTheme.sandBorder),
                              AnimatedBuilder(
                                animation: _progress,
                                builder: (BuildContext context, _) {
                                  return FractionallySizedBox(
                                    widthFactor: _progress.value.clamp(0.0, 1.0),
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      decoration: const BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: <Color>[
                                            AppTheme.saffron,
                                            AppTheme.amberWarm,
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Opening your table...',
                        style: TextStyle(
                          color: AppTheme.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
