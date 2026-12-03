import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/motion/motion_widgets.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/core/widgets/progress_bar.dart';
import 'package:glossa_app/core/widgets/xp_tip_banner.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';

class BattleLoadingScreen extends ConsumerStatefulWidget {
  const BattleLoadingScreen({super.key});

  @override
  ConsumerState<BattleLoadingScreen> createState() =>
      _BattleLoadingScreenState();
}

class _BattleLoadingScreenState extends ConsumerState<BattleLoadingScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _returningToTown = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: GlossaMotion.loadingDuration,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final activeLessonId = ref.read(gameStateProvider).activeLessonId;
      if (activeLessonId == null) {
        _returningToTown = true;
      }
      _controller.forward();
    });

    _controller.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        if (_returningToTown) {
          ref.read(gameStateProvider.notifier).resetLesson();
          context.go(AppRoutes.townLoading);
          return;
        }
        // Always route to the unified lesson runner which handles all exercise
        // types in sequence. The old per-type routes are kept for backwards
        // compatibility but are no longer used by the battle loading flow.
        context.go(AppRoutes.lessonRunner);
      }
    });
  }

  void _handleCancel() {
    _returningToTown = true;
  }

  @override
  Widget build(BuildContext context) {
    final gs = ref.watch(gameStateProvider);
    final lesson = ref.watch(activeLessonProvider);
    final enemy = LessonEnemy.forLesson(
      gs.activeLessonId,
      isCheckpoint: lesson?.isCheckpoint ?? false,
      isCapstone: lesson?.isCapstone ?? false,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleCancel();
      },
      child: Scaffold(
        backgroundColor: GlossaColors.loadingBackground,
        body: SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.pagePadding,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height:
                            MediaQuery.of(context).padding.top + Spacing.xxxl,
                      ),
                      Text(
                        'Preparing for battle',
                        style: GlossaTypography.displayMediumOnDark.copyWith(
                          fontSize: 34,
                        ),
                      ),
                      const SizedBox(height: Spacing.md),
                      Text(
                        'Getting your gear ready...',
                        style: GlossaTypography.bodyMediumOnDark,
                      ),
                      const Spacer(),
                      // VS Scene
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final heroSize =
                              ((constraints.maxWidth - Spacing.md * 2 - 52) / 2)
                                  .clamp(60.0, 140.0)
                                  .toDouble();
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Hero
                              SizedBox(
                                width: heroSize,
                                child: Column(
                                  children: [
                                    HeroAvatar(
                                      heroIndex: gs.user.heroIndex,
                                      level: gs.user.level,
                                      size: heroSize,
                                      showBorder: false,
                                      backgroundColor: Colors.transparent,
                                      animateIdle: true,
                                    ),
                                    const SizedBox(height: Spacing.sm),
                                    Text(
                                      gs.user.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: GlossaTypography.labelMedium
                                          .copyWith(color: GlossaColors.white),
                                    ),
                                    const SizedBox(height: 4),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Spacing.md,
                                ),
                                child: Text(
                                  'VS',
                                  style: GlossaTypography.displayLarge.copyWith(
                                    color: GlossaColors.yellowPrimary,
                                    fontSize: 32,
                                  ),
                                ),
                              ),
                              // Enemy assigned to this lesson in the enemies sheet.
                              SizedBox(
                                width: heroSize,
                                child: Column(
                                  children: [
                                    IdleBobbing(
                                      offsetDistance: 3.5,
                                      child: enemy == null
                                          ? SizedBox(
                                              width: heroSize,
                                              height: heroSize,
                                            )
                                          : LessonEnemyPortrait(
                                              enemy: enemy,
                                              size: heroSize,
                                            ),
                                    ),
                                    const SizedBox(height: Spacing.sm),
                                    Text(
                                      enemy?.name ?? 'Enemy',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: GlossaTypography.labelMedium
                                          .copyWith(color: GlossaColors.white),
                                    ),
                                    if (enemy?.isBoss ?? false)
                                      Text(
                                        enemy!.isFinalBoss
                                            ? 'FINAL BOSS'
                                            : 'BOSS',
                                        maxLines: 1,
                                        style: GlossaTypography.labelSmall
                                            .copyWith(
                                              color: GlossaColors.redAction,
                                            ),
                                      ),
                                    const SizedBox(height: 4),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const Spacer(),
                      AnimatedBuilder(
                        animation: _controller,
                        builder: (_, _) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SegmentedProgressBar(progress: _controller.value),
                            const SizedBox(height: Spacing.md),
                            Text(
                              'Loading battle... ${(_controller.value * 100).round()}%',
                              style: GlossaTypography.headlineLargeOnDark
                                  .copyWith(
                                    color: const Color(0xFFFFFFC3),
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Spacing.xxl),
                      const XpTipBanner(
                        tip: 'Answer exercises accurately and conquer the lesson to earn rewards!',
                      ),
                      const SizedBox(height: Spacing.xxl),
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
