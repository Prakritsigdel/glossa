import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/core/widgets/progress_bar.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

/// Minimum splash-screen display duration (3 seconds).
const _kMinSplashDuration = Duration(seconds: 3);

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  Timer? _minDurationTimer;
  bool _minDurationElapsed = false;
  bool _initializationComplete = false;

  void _navigateNext() {
    if (!mounted) return;
    if (!_minDurationElapsed || !_initializationComplete) return;
    final state = ref.read(gameStateProvider);
    if (state.isAuthenticated) {
      context.go(destinationForAuthenticatedUser(state.user));
    } else {
      context.go(AppRoutes.welcome);
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: GlossaMotion.loadingDuration,
    )..forward();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() => _minDurationElapsed = true);
        _navigateNext();
      }
    });
    // Run session restoration concurrently with the splash display.
    ref.read(gameStateProvider.notifier).restoreSession().then((_) {
      if (!mounted) return;
      setState(() => _initializationComplete = true);
      _navigateNext();
    });
    // Enforce a minimum 3-second splash duration.
    _minDurationTimer = Timer(_kMinSplashDuration, () {
      if (!mounted) return;
      setState(() => _minDurationElapsed = true);
      _navigateNext();
    });
  }

  @override
  void dispose() {
    _minDurationTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _skip() {
    // Skip is disabled: the splash must show for at least 3 seconds
    // and initialization must complete before navigating.
    if (_minDurationElapsed && _initializationComplete) {
      _navigateNext();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GlossaColors.loadingBackground,
      body: GestureDetector(
        onTap: _skip,
        behavior: HitTestBehavior.opaque,
        child: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(flex: 3),
                    const HeroAvatar(
                      heroIndex: 0,
                      level: 1,
                      size: 128,
                      showBorder: false,
                      backgroundColor: Colors.transparent,
                      animateIdle: true,
                    ),
                    const SizedBox(height: Spacing.sm),
                    // Shadow oval
                    Container(
                      width: 60,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const Spacer(flex: 2),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.pagePadding,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Loading your realm...',
                          style: GlossaTypography.displayMediumOnDark,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.pagePadding,
                      ),
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SegmentedProgressBar(progress: _controller.value),
                            const SizedBox(height: Spacing.md),
                            const SizedBox(height: Spacing.sm),
                            Text(
                              'Preparing your language adventure.',
                              style: GlossaTypography.bodyMediumOnDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: Spacing.xxxl),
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
