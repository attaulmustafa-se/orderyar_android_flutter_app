import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';

/// Branded Splash Screen with multi-stage animations introducing Orderyar
/// before transitioning cleanly into the onboarding flow.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _introController;
  late final AnimationController _pulseController;

  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoTilt;

  late final Animation<double> _haloScale;
  late final Animation<double> _haloOpacity;

  late final Animation<double> _titleOpacity;
  late final Animation<Offset> _titleSlide;

  late final Animation<double> _taglineOpacity;
  late final Animation<Offset> _taglineSlide;

  late final Animation<double> _progress;
  late final Animation<double> _footerOpacity;

  Timer? _navTimer;

  @override
  void initState() {
    super.initState();

    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    _logoOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.0, 0.28, curve: Curves.easeOut),
    );
    _logoScale = Tween<double>(begin: 0.56, end: 1.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.44, curve: Curves.easeOutBack),
      ),
    );
    _logoTilt = Tween<double>(begin: -0.055, end: 0.0).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.0, 0.40, curve: Curves.easeOutCubic),
      ),
    );

    _haloScale = Tween<double>(begin: 0.65, end: 1.55).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.08, 0.68, curve: Curves.easeOutCubic),
      ),
    );
    _haloOpacity = TweenSequence<double>(<TweenSequenceItem<double>>[
      TweenSequenceItem<double>(tween: Tween<double>(begin: 0.0, end: 0.55), weight: 30),
      TweenSequenceItem<double>(tween: Tween<double>(begin: 0.55, end: 0.0), weight: 70),
    ]).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.08, 0.72, curve: Curves.easeOut),
      ),
    );

    _titleOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.24, 0.52, curve: Curves.easeOut),
    );
    _titleSlide = Tween<Offset>(begin: const Offset(0, 0.35), end: Offset.zero).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.24, 0.56, curve: Curves.easeOutCubic),
      ),
    );

    _taglineOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.40, 0.68, curve: Curves.easeOut),
    );
    _taglineSlide = Tween<Offset>(begin: const Offset(0, 0.4), end: Offset.zero).animate(
      CurvedAnimation(
        parent: _introController,
        curve: const Interval(0.40, 0.72, curve: Curves.easeOutCubic),
      ),
    );

    _footerOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.48, 0.78, curve: Curves.easeOut),
    );
    _progress = CurvedAnimation(
      parent: _introController,
      curve: const Interval(0.14, 0.98, curve: Curves.easeInOutCubic),
    );

    _introController.forward();

    _navTimer = Timer(const Duration(milliseconds: 2200), _navigateNext);
  }

  Future<void> _navigateNext() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    // Wait briefly if session restoration is still completing on slow mobile data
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
    _pulseController.dispose();
    _introController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: const Color(0xFF14100E),
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: AppTheme.espresso,
        body: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.18),
              radius: 1.05,
              colors: <Color>[
                Color(0xFF33231C),
                AppTheme.espresso,
                Color(0xFF14100E),
              ],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: <Widget>[
                // Subtle ambient floating golden sparks
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (BuildContext context, _) {
                    final float = math.sin(_pulseController.value * math.pi) * 6;
                    return Positioned.fill(
                      child: IgnorePointer(
                        child: Stack(
                          children: <Widget>[
                            _AmbientDot(top: 165 + float, left: 54, size: 6, opacity: 0.35),
                            _AmbientDot(top: 230 - float, right: 64, size: 8, opacity: 0.28),
                            _AmbientDot(bottom: 210 + float, left: 78, size: 5, opacity: 0.22),
                            _AmbientDot(bottom: 160 - float, right: 52, size: 7, opacity: 0.3),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                // Main centered logo + wordmark
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SizedBox(
                          height: 176,
                          width: 176,
                          child: Stack(
                            alignment: Alignment.center,
                            children: <Widget>[
                              // Expanding ripple ring
                              AnimatedBuilder(
                                animation: _introController,
                                builder: (BuildContext context, _) {
                                  return Transform.scale(
                                    scale: _haloScale.value,
                                    child: Opacity(
                                      opacity: _haloOpacity.value,
                                      child: Container(
                                        height: 120,
                                        width: 120,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: AppTheme.goldAccent.withValues(alpha: 0.8),
                                            width: 1.6,
                                          ),
                                          gradient: RadialGradient(
                                            colors: <Color>[
                                              AppTheme.saffron.withValues(alpha: 0.25),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              // Soft breathing glow halo behind badge
                              AnimatedBuilder(
                                animation: _pulseController,
                                builder: (BuildContext context, _) {
                                  final glowScale = 0.94 + (_pulseController.value * 0.14);
                                  final glowAlpha = 0.22 + (_pulseController.value * 0.14);
                                  return Transform.scale(
                                    scale: glowScale,
                                    child: Container(
                                      height: 128,
                                      width: 128,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        boxShadow: <BoxShadow>[
                                          BoxShadow(
                                            color: AppTheme.saffron.withValues(alpha: glowAlpha),
                                            blurRadius: 46,
                                            spreadRadius: 6,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                              // Custom Orderyar emblem reveal
                              AnimatedBuilder(
                                animation: _introController,
                                builder: (BuildContext context, Widget? child) {
                                  return Opacity(
                                    opacity: _logoOpacity.value,
                                    child: Transform.rotate(
                                      angle: _logoTilt.value,
                                      child: Transform.scale(
                                        scale: _logoScale.value,
                                        child: child,
                                      ),
                                    ),
                                  );
                                },
                                child: Image.asset(
                                  'assets/images/orderyar_logo.png',
                                  height: 126,
                                  width: 126,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        SlideTransition(
                          position: _titleSlide,
                          child: FadeTransition(
                            opacity: _titleOpacity,
                            child: const Text(
                              'Orderyar',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 38,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.8,
                                height: 1.05,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SlideTransition(
                          position: _taglineSlide,
                          child: FadeTransition(
                            opacity: _taglineOpacity,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: AppTheme.goldAccent.withValues(alpha: 0.28),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Icon(
                                    Icons.auto_awesome_rounded,
                                    color: AppTheme.goldAccent,
                                    size: 14,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Pakistani Kitchen · AI Ordering',
                                    style: TextStyle(
                                      color: AppTheme.goldAccent,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Animated loading bar footer
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 40,
                  child: FadeTransition(
                    opacity: _footerOpacity,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SizedBox(
                          width: 150,
                          height: 4,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: Stack(
                              children: <Widget>[
                                Container(color: Colors.white.withValues(alpha: 0.12)),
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
                                              AppTheme.goldAccent,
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
                        Text(
                          'Preparing fresh flavors...',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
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
      ),
    );
  }
}

class _AmbientDot extends StatelessWidget {
  const _AmbientDot({
    this.top,
    this.bottom,
    this.left,
    this.right,
    required this.size,
    required this.opacity,
  });

  final double? top;
  final double? bottom;
  final double? left;
  final double? right;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: Container(
        height: size,
        width: size,
        decoration: BoxDecoration(
          color: AppTheme.goldAccent.withValues(alpha: opacity),
          shape: BoxShape.circle,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: AppTheme.goldAccent.withValues(alpha: opacity * 0.8),
              blurRadius: size * 2,
            ),
          ],
        ),
      ),
    );
  }
}
