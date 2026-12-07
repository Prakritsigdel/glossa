import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';
import 'package:glossa_app/features/progression/widgets/celebration_widgets.dart';
import 'package:glossa_app/features/progression/widgets/result_milestones.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

class LevelUpScreen extends ConsumerStatefulWidget {
  const LevelUpScreen({super.key});

  @override
  ConsumerState<LevelUpScreen> createState() => _LevelUpScreenState();
}

class _LevelUpScreenState extends ConsumerState<LevelUpScreen> {
  bool _navigating = false;

  Future<void> _continue(GameState gs) async {
    if (_navigating) return;
    setState(() => _navigating = true);
    final router = GoRouter.of(context);
    final notifier = ref.read(gameStateProvider.notifier);
    if (gs.lastDefeated && gs.activeLessonId != null) {
      final lessonId = gs.activeLessonId!;
      notifier.resetLesson();
      await notifier.startLesson(lessonId);
      if (!mounted) return;
      router.go(AppRoutes.battleLoading);
      return;
    }
    if (gs.lastPassed &&
        gs.lastLevelUp &&
        heroSpriteAsset(gs.user.heroIndex, gs.lastOldLevel) !=
            heroSpriteAsset(gs.user.heroIndex, gs.lastNewLevel)) {
      router.go(AppRoutes.heroUpgrade);
      return;
    }
    if (!gs.lastPassed && gs.activeLessonId != null) {
      await notifier.startLesson(gs.activeLessonId!);
      if (!mounted) return;
      router.go(AppRoutes.battleLoading);
    } else {
      notifier.resetLesson();
      if (mounted) router.go(AppRoutes.townLoading);
    }
  }

  Future<void> _returnToTown() async {
    if (_navigating) return;
    setState(() => _navigating = true);
    ref.read(gameStateProvider.notifier).resetLesson();
    if (mounted) context.go(AppRoutes.townLoading);
  }

  /// Compact chips that keep the checkpoint, replay and mistake details of
  /// the previous results screen without loosening the compact layout.
  List<String> _detailChips(GameState gs, Lesson? lesson) {
    final labels = <String>[];
    if (lesson?.isCheckpoint == true) {
      labels.add('Checkpoint · ${gs.lastPassingThreshold}% required');
    }
    if (gs.lastAlreadyCompleted) labels.add('Replay');
    if (gs.lastXpEarned != gs.lastEarnedXp) {
      // A replay (or a run below the previous best) earns a different amount
      // of XP than the lesson itself is worth. Both numbers stay visible so
      // the reward never looks bigger than it is.
      labels.add('Credited ${gs.lastXpEarned} XP');
    }
    if (gs.lastMistakesCorrected > 0) {
      labels.add('Mistakes corrected: ${gs.lastMistakesCorrected}');
    }
    if (gs.lastTotalQuestions > 0) {
      // The backend treats a corrected review answer as mastered; the label
      // says so explicitly instead of implying first-attempt accuracy.
      final mastered =
          'Mastered: ${gs.lastMasteredExercises}/${gs.lastTotalQuestions}';
      labels.add(
        gs.lastMistakesCorrected > 0 ? '$mastered (includes corrections)' : mastered,
      );
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final gs = ref.watch(gameStateProvider);
    final user = gs.user;
    Lesson? lesson;
    for (final candidate in gs.lessons) {
      if (candidate.id == gs.activeLessonId) {
        lesson = candidate;
        break;
      }
    }
    final enemy = LessonEnemy.forLesson(
      gs.activeLessonId,
      isCheckpoint: lesson?.isCheckpoint ?? false,
      isCapstone: lesson?.isCapstone ?? false,
    );
    final accuracy = (gs.lastScore * 100).round();
    final xpProgress = user.xpToNextLevel <= 0
        ? 0.0
        : (user.xpInLevel / user.xpToNextLevel).clamp(0.0, 1.0);
    final milestoneLabels = lessonMilestones(
      gs,
      isCheckpoint: lesson?.isCheckpoint ?? false,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ref.read(gameStateProvider.notifier).resetLesson();
          context.go(AppRoutes.townLoading);
        }
      },
      child: Scaffold(
        backgroundColor: GlossaColors.blueDeep,
        body: SafeArea(
          top: false,
          bottom: true,
          child: Column(
            children: [
              SizedBox(height: MediaQuery.of(context).padding.top),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.pagePadding,
                    Spacing.lg,
                    Spacing.pagePadding,
                    Spacing.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        gs.lastDefeated
                            ? 'Battle Defeated'
                            : (gs.lastPassed ? 'Lesson complete!' : 'Try again!'),
                        textAlign: TextAlign.center,
                        style: GlossaTypography.displaySmall.copyWith(
                          color: GlossaColors.creamPale,
                          fontSize: 36,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: Spacing.xs),
                      Text(
                        '${lesson?.unitTitle ?? lesson?.subtitle ?? 'Lesson'} · ${lesson?.title ?? ''}',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GlossaTypography.bodyMedium.copyWith(
                          color: GlossaColors.creamPale,
                        ),
                      ),
                      const SizedBox(height: Spacing.lg),
                      if (gs.lastLevelUp) ...[
                        LevelUpBanner(newLevel: user.level),
                        const SizedBox(height: Spacing.md),
                      ],
                      _BattleCompleteCard(
                        heroIndex: user.heroIndex,
                        heroLevel: user.level,
                        heroClassName: user.heroClassName,
                        enemy: enemy,
                        enemyDefeated: gs.lastPassed && !gs.lastDefeated,
                        heroDefeated: gs.lastDefeated,
                      ),
                      const SizedBox(height: Spacing.lg),
                      Row(
                        children: [
                          Expanded(
                            child: _MetricCard(
                              title: 'XP earned',
                              value: gs.lastDefeated ? '+0' : '+${gs.lastEarnedXp}',
                              animatedValue: gs.lastDefeated ? 0 : gs.lastEarnedXp,
                              valuePrefix: '+',
                              detail: gs.lastDefeated ? 'no rewards on defeat' : 'of ${gs.lastXpMax} max',
                            ),
                          ),
                          const SizedBox(width: Spacing.sm),
                          Expanded(
                            child: _MetricCard(
                              title: gs.lastDefeated ? 'Lives' : 'Correct',
                              value: gs.lastDefeated
                                  ? '${gs.livesRemaining} / ${gs.maxLives}'
                                  : '${gs.lastCorrectAnswers} / ${gs.lastTotalQuestions}',
                              detail: gs.lastDefeated ? 'lives remaining' : '$accuracy% accuracy',
                            ),
                          ),
                          const SizedBox(width: Spacing.sm),
                          Expanded(
                            child: _MetricCard(
                              title: 'Streak',
                              value: '${user.streak}',
                              detail: 'day streak',
                            ),
                          ),
                        ],
                      ),
                      if (gs.lastDefeated) ...[
                        const SizedBox(height: Spacing.sm),
                        Container(
                          padding: const EdgeInsets.all(Spacing.md),
                          decoration: BoxDecoration(
                            color: GlossaColors.white.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(Spacing.cardRadius),
                            border: Border.all(color: GlossaColors.creamPale.withValues(alpha: 0.35), width: 1.5),
                          ),
                          child: Text(
                            'You lost all 3 lives. Mistakes this run: ${gs.answers.values.where((a) => a['correct'] == false).length}. Correct answers before defeat: ${gs.correctAnswersInLesson}.',
                            textAlign: TextAlign.center,
                            style: GlossaTypography.bodyMedium.copyWith(color: GlossaColors.creamPale),
                          ),
                        ),
                      ],
                      if (_detailChips(gs, lesson).isNotEmpty) ...[
                        const SizedBox(height: Spacing.sm),
                        _DetailChips(labels: _detailChips(gs, lesson)),
                      ],
                      if (milestoneLabels.isNotEmpty) ...[
                        const SizedBox(height: Spacing.sm),
                        MilestoneBadges(labels: milestoneLabels),
                      ],
                      const SizedBox(height: Spacing.lg),
                      _XpProgressCard(
                        level: user.level,
                        currentXp: user.xpInLevel,
                        nextLevelXp: user.xpToNextLevel,
                        progress: xpProgress,
                      ),
                      if (gs.lastStatGains.isNotEmpty) ...[
                        const SizedBox(height: Spacing.lg),
                        _HeroStatsCard(gains: gs.lastStatGains),
                      ],
                      const SizedBox(height: Spacing.lg),
                      _NewWordsCard(words: gs.lastNewVocabulary),
                      const SizedBox(height: Spacing.xl),
                      if (gs.lastDefeated) ...[
                        _ContinueButton(
                          label: 'Retry Lesson',
                          loading: _navigating,
                          onTap: _navigating ? null : () => _continue(gs),
                        ),
                        const SizedBox(height: Spacing.sm),
                        _ContinueButton(
                          label: 'Return to Town',
                          loading: false,
                          onTap: _navigating ? null : () => _returnToTown(),
                        ),
                      ] else
                        _ContinueButton(
                          label: gs.lastPassed ? 'Continue' : 'Retry Lesson',
                          loading: _navigating,
                          onTap: _navigating ? null : () => _continue(gs),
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

class _BattleCompleteCard extends StatelessWidget {
  const _BattleCompleteCard({
    required this.heroIndex,
    required this.heroLevel,
    required this.heroClassName,
    required this.enemy,
    required this.enemyDefeated,
    this.heroDefeated = false,
  });

  final int heroIndex;
  final int heroLevel;
  final String heroClassName;
  final LessonEnemy? enemy;
  final bool enemyDefeated;
  final bool heroDefeated;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 2.03,
    child: Container(
      decoration: BoxDecoration(
        color: GlossaColors.yellowPrimary,
        borderRadius: BorderRadius.circular(Spacing.cardRadius + 2),
        border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
        boxShadow: const [GlossaColors.hardCardShadow],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Spacing.cardRadius),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final heroSize = constraints.maxHeight * .64;
            return Stack(
              children: [
                Positioned(
                  left: 20,
                  top: 18,
                  child: Text('+', style: _sparkleStyle(24)),
                ),
                Positioned(
                  left: constraints.maxWidth * .36,
                  top: 24,
                  child: Text('+', style: _sparkleStyle(22)),
                ),
                Positioned(
                  right: 22,
                  top: 26,
                  child: Text('+', style: _sparkleStyle(20)),
                ),
                Positioned(
                  left: constraints.maxWidth * .16,
                  top: 50,
                  child: Text('+', style: _sparkleStyle(20)),
                ),
                Positioned(
                  left: 28,
                  bottom: 34,
                  child: enemyDefeated
                      ? VictoryHeroArt(
                          heroIndex: heroIndex,
                          heroLevel: heroLevel,
                          heroClassName: heroClassName,
                          size: heroSize,
                        )
                      : HeroAvatar(
                          heroIndex: heroIndex,
                          level: heroLevel,
                          size: heroSize,
                          showBorder: false,
                          backgroundColor: Colors.transparent,
                          animateIdle: true,
                        ),
                ),
                if (enemy != null)
                  Positioned(
                    right: 32,
                    bottom: 34,
                    child: Opacity(
                      opacity: enemyDefeated ? .52 : 1,
                      child: LessonEnemyPortrait(
                        enemy: enemy!,
                        size: heroSize * .88,
                      ),
                    ),
                  ),
                if (enemyDefeated)
                  Positioned(
                    right: constraints.maxWidth * .10,
                    top: 26,
                    child: const _KoBurst(),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 8,
                  child: Center(
                    child: Container(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * .68,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.md,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: GlossaColors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: GlossaColors.blueNavy,
                          width: 2,
                        ),
                      ),
                      child: Text(
                        heroDefeated
                            ? 'Battle Defeated'
                            : (enemyDefeated
                                ? '${enemy?.name ?? 'Enemy'} defeated'
                                : 'Battle complete'),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GlossaTypography.labelSmall.copyWith(
                          color: GlossaColors.blueNavy,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  TextStyle _sparkleStyle(double size) => TextStyle(
    fontSize: size,
    height: 1,
    fontWeight: FontWeight.w700,
    color: GlossaColors.creamPale,
  );
}

class _KoBurst extends StatelessWidget {
  const _KoBurst();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 42,
    height: 42,
    child: CustomPaint(
      painter: _BurstPainter(),
      child: Center(
        child: Text(
          'KO',
          style: GlossaTypography.labelSmall.copyWith(
            color: GlossaColors.white,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 0,
          ),
        ),
      ),
    ),
  );
}

class _BurstPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final path = Path();
    const points = 12;
    for (var index = 0; index < points * 2; index++) {
      final angle = -math.pi / 2 + index * math.pi / points;
      final radius = index.isEven ? size.width * .48 : size.width * .34;
      final point = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      if (index == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = GlossaColors.redAction
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = GlossaColors.blueNavy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DetailChips extends StatelessWidget {
  const _DetailChips({required this.labels});

  final List<String> labels;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: Spacing.xs,
    runSpacing: Spacing.xs,
    children: [
      for (final label in labels)
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.sm,
            vertical: 3,
          ),
          decoration: BoxDecoration(
            color: GlossaColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GlossaColors.blueNavy, width: 2),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GlossaTypography.labelSmall.copyWith(
              color: GlossaColors.blueNavy,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ),
    ],
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.detail,
    this.animatedValue,
    this.valuePrefix = '',
  });

  final String title;
  final String value;
  final String detail;
  final int? animatedValue;
  final String valuePrefix;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 74),
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
    decoration: BoxDecoration(
      color: GlossaColors.white,
      borderRadius: BorderRadius.circular(Spacing.cardRadius),
      border: Border.all(color: GlossaColors.blueNavy, width: 2),
      boxShadow: const [GlossaColors.hardCardShadow],
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(title, maxLines: 1, style: GlossaTypography.labelSmall),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: animatedValue == null
              ? Text(
                  value,
                  style: GlossaTypography.headlineLarge.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                )
              : AnimatedCountingText(
                  value: animatedValue!,
                  prefix: valuePrefix,
                  style: GlossaTypography.headlineLarge.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
        ),
        Text(
          detail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GlossaTypography.labelSmall.copyWith(letterSpacing: 0),
        ),
      ],
    ),
  );
}

class _ContinueButton extends StatelessWidget {
  const _ContinueButton({
    required this.label,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: loading ? null : onTap,
    child: Container(
      height: 54,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: GlossaColors.redAction,
        borderRadius: BorderRadius.circular(Spacing.buttonRadius),
        border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
        boxShadow: const [
          BoxShadow(color: GlossaColors.blueNavy, offset: Offset(0, 6)),
        ],
      ),
      child: loading
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: GlossaColors.white,
              ),
            )
          : Text(
              label,
              style: GlossaTypography.labelLarge.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
    ),
  );
}

class _XpProgressCard extends StatelessWidget {
  const _XpProgressCard({
    required this.level,
    required this.currentXp,
    required this.nextLevelXp,
    required this.progress,
  });

  final int level;
  final int currentXp;
  final int nextLevelXp;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final remaining = (nextLevelXp - currentXp).clamp(0, nextLevelXp);
    return Container(
      padding: const EdgeInsets.all(Spacing.sm),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.sm,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: GlossaColors.yellowPrimary,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GlossaColors.blueNavy, width: 2),
                ),
                child: Text(
                  'Lv $level',
                  style: GlossaTypography.labelSmall.copyWith(
                    color: GlossaColors.blueNavy,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Expanded(
                child: Text(
                  '$currentXp / $nextLevelXp XP',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlossaTypography.labelMedium.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Flexible(
                child: Text(
                  'Lv ${level + 1} in $remaining XP',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: GlossaTypography.bodySmall,
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          Container(
            height: 14,
            decoration: BoxDecoration(
              color: GlossaColors.white,
              border: Border.all(color: GlossaColors.blueNavy, width: 2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LayoutBuilder(
                builder: (context, constraints) => Align(
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: GlossaMotion.duration(
                      context,
                      GlossaMotion.xpFill,
                    ),
                    curve: Curves.easeOutCubic,
                    builder: (context, animatedProgress, _) => SizedBox(
                      width: constraints.maxWidth * animatedProgress,
                      height: constraints.maxHeight,
                      child: const ColoredBox(color: GlossaColors.redAction),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroStatsCard extends StatelessWidget {
  const _HeroStatsCard({required this.gains});

  final Map<String, int> gains;

  @override
  Widget build(BuildContext context) {
    const colors = <String, Color>{
      'hp': GlossaColors.redAction,
      'speed': GlossaColors.yellowPrimary,
      'magic': GlossaColors.blueDeep,
      'attack': GlossaColors.blueBrand,
      'defense': Color(0xFFB9D7F5),
    };
    return Container(
      padding: const EdgeInsets.all(Spacing.sm),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hero stats up',
            style: GlossaTypography.labelMedium.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: Spacing.xs),
          Wrap(
            spacing: Spacing.xs,
            runSpacing: Spacing.xs,
            children: gains.entries.map((entry) {
              final color = colors[entry.key] ?? GlossaColors.yellowPrimary;
              final darkText =
                  color == GlossaColors.yellowPrimary ||
                  color == const Color(0xFFB9D7F5);
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: GlossaColors.blueNavy, width: 2),
                ),
                child: Text(
                  '${entry.key.toUpperCase()} +${entry.value}',
                  style: GlossaTypography.labelSmall.copyWith(
                    color: darkText
                        ? GlossaColors.blueNavy
                        : GlossaColors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _NewWordsCard extends StatelessWidget {
  const _NewWordsCard({required this.words});

  final List<Map<String, dynamic>> words;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Spacing.sm),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'New words (${words.length})',
          style: GlossaTypography.labelMedium.copyWith(
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: Spacing.xs),
        if (words.isEmpty)
          Text(
            'Keep going to learn new words.',
            style: GlossaTypography.bodySmall,
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var index = 0; index < words.length; index++) ...[
                  if (index > 0) const SizedBox(width: Spacing.xs),
                  Container(
                    constraints: const BoxConstraints(minWidth: 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.sm,
                      vertical: Spacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: GlossaColors.creamPale,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: GlossaColors.blueNavy,
                        width: 2,
                      ),
                    ),
                    child: Text(
                      words[index]['newari']?.toString() ?? '',
                      textAlign: TextAlign.center,
                      style: GlossaTypography.devanagariSmall.copyWith(
                        fontSize: 18,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    ),
  );
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: GlossaColors.white,
  borderRadius: BorderRadius.circular(Spacing.cardRadius),
  border: Border.all(color: GlossaColors.blueNavy, width: 2),
  boxShadow: const [GlossaColors.hardCardShadow],
);
