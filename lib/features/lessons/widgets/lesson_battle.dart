import 'package:flutter/material.dart';

import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/core/widgets/progress_bar.dart';
import 'package:glossa_app/core/widgets/simple_illustration.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';
import 'package:glossa_app/shared/models/course_models.dart';

/// Lighter card shadow that keeps the RPG offset style without the heavy
/// thump of the full [GlossaColors.hardCardShadow] on every answer tile.
const List<BoxShadow> kLessonCardShadow = [
  BoxShadow(color: GlossaColors.blueNavy, offset: Offset(2, 3), blurRadius: 0),
];

/// Battle and rematch HUD used throughout the lesson runner.
class LessonBattleHud extends StatelessWidget {
  const LessonBattleHud({
    super.key,
    required this.heroIndex,
    required this.heroLevel,
    required this.heroName,
    required this.enemy,
    required this.currentStep,
    required this.totalSteps,
    required this.exerciseXp,
    required this.onLeave,
    this.rematch = false,
    this.battlefield,
    this.statusLabel,
    this.maxLives = 3,
    this.livesRemaining = 3,
    this.enemyHpMax,
    this.enemyHpRemaining,
  });

  final int heroIndex;
  final int heroLevel;
  final String heroName;
  final LessonEnemy? enemy;
  final int currentStep;
  final int totalSteps;
  final int exerciseXp;
  final VoidCallback onLeave;
  final bool rematch;

  /// Optional step/review counter shown under the segmented progress.
  ///
  /// The segmented progress itself stays the primary progress indicator; the
  /// label only names the current position so a mistake review still reads
  /// "Review 1 of 3" instead of an anonymous bar.
  final String? statusLabel;

  /// Optional animated combat layer.
  ///
  /// The combat arena renders the hero, the enemy and every battle effect
  /// inside this battlefield container. When it is provided the static
  /// character portraits are *not* drawn, so a character is never rendered
  /// twice at the same time.
  final Widget? battlefield;

  final int maxLives;
  final int livesRemaining;
  final int? enemyHpMax;
  final int? enemyHpRemaining;

  Widget _progressSegments() => Row(
    children: [
      for (var index = 0; index < totalSteps; index++) ...[
        if (index > 0) const SizedBox(width: 4),
        Expanded(
          child: Container(
            height: 15,
            decoration: BoxDecoration(
              color: index < currentStep
                  ? GlossaColors.redAction
                  : GlossaColors.white,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: GlossaColors.blueNavy, width: 2),
            ),
          ),
        ),
      ],
    ],
  );

  Widget _cloud(double width) => SizedBox(
    width: width,
    height: 24,
    child: Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Positioned(
          bottom: 0,
          child: Container(
            width: width,
            height: 12,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF4FF),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: width * .24,
          child: Container(
            width: width * .46,
            height: 17,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF4FF),
              borderRadius: BorderRadius.circular(20),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _namePill(String label, {double width = 118}) => Container(
    width: width,
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: GlossaColors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: GlossaColors.blueNavy, width: 2),
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: GlossaTypography.labelSmall.copyWith(fontWeight: FontWeight.w800),
    ),
  );

  Widget _arena() => LayoutBuilder(
    builder: (context, constraints) {
      // The battlefield keeps the 3:2 shape of the new HUD, but it never
      // grows past the height a lesson can spare on a short viewport. A wide
      // screen therefore shows a centered battlefield instead of pushing the
      // exercise cards off the bottom.
      final viewportHeight = MediaQuery.sizeOf(context).height;
      final maxArenaHeight = (viewportHeight * 0.36).clamp(148.0, 260.0);
      final maxArenaWidth = maxArenaHeight * 1.5;
      final arenaWidth = constraints.maxWidth < maxArenaWidth
          ? constraints.maxWidth
          : maxArenaWidth;
      final arenaHeight = arenaWidth / 1.5;
      return Center(
        child: SizedBox(
          width: arenaWidth,
          height: arenaHeight,
          child: _battlefieldContainer(),
        ),
      );
    },
  );

  Widget _battlefieldContainer() => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final spriteSize = width * (rematch ? .27 : .29);
      final groundColor = rematch
          ? GlossaColors.blueDeep
          : GlossaColors.yellowPrimary;
      return Container(
        decoration: BoxDecoration(
          color: rematch
              ? GlossaColors.loadingBackground
              : GlossaColors.blueBright,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
          boxShadow: kLessonCardShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: height * .25,
                child: ColoredBox(color: groundColor),
              ),
              if (!rematch) ...[
                Positioned(
                  left: width * .05,
                  top: height * .16,
                  child: _cloud(width * .17),
                ),
                Positioned(
                  right: width * .09,
                  top: height * .26,
                  child: _cloud(width * .15),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: height * .17,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(
                      9,
                      (_) => Container(
                        width: 15,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE7B83D),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ] else ...[
                for (final point in const [
                  Offset(.08, .20),
                  Offset(.47, .22),
                  Offset(.84, .17),
                  Offset(.62, .38),
                  Offset(.16, .40),
                ])
                  Positioned(
                    left: width * point.dx,
                    top: height * point.dy,
                    child: const Icon(
                      Icons.square_rounded,
                      size: 5,
                      color: GlossaColors.yellowPrimary,
                    ),
                  ),
              ],
              if (rematch) ...[
                Positioned(
                  top: 10,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: GlossaColors.redAction,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: GlossaColors.blueNavy,
                          width: 2,
                        ),
                      ),
                      child: Text(
                        'REMATCH',
                        style: GlossaTypography.labelMedium.copyWith(
                          color: GlossaColors.white,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
                Positioned(
                  left: 12,
                  top: rematch ? 48 : (statusLabel != null ? 40 : 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: GlossaColors.white.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: GlossaColors.blueNavy, width: 1.5),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < maxLives; i++) ...[
                          if (i > 0) const SizedBox(width: 3),
                          Icon(
                            i < livesRemaining ? Icons.favorite : Icons.favorite_border,
                            size: 18,
                            color: i < livesRemaining
                                ? GlossaColors.redAction
                                : const Color(0xFFB9C5D4),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              // The VS badge sits below the combat layer so a spell, a
              // slash or a flying enemy can never be hidden behind it.
              Positioned(
                left: width * .5 - 22,
                top: height * .14,
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: rematch
                        ? GlossaColors.redAction
                        : GlossaColors.yellowPrimary,
                    shape: BoxShape.circle,
                    border: Border.all(color: GlossaColors.blueNavy, width: 3),
                    boxShadow: const [
                      BoxShadow(
                        color: GlossaColors.blueNavy,
                        offset: Offset(2, 3),
                      ),
                    ],
                  ),
                  child: Text(
                    'VS',
                    style: GlossaTypography.headlineSmall.copyWith(
                      color: rematch
                          ? GlossaColors.white
                          : GlossaColors.blueNavy,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ),
              ),
              // The step / review counter sits in the empty sky corner of the
              // battlefield, so it names the current position without
              // stealing vertical space from the exercise cards.
              if (statusLabel != null)
                Positioned(
                  left: 10,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: GlossaColors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: GlossaColors.blueNavy,
                        width: 2,
                      ),
                    ),
                    child: Text(
                      statusLabel!,
                      maxLines: 1,
                      style: GlossaTypography.labelSmall.copyWith(
                        color: rematch
                            ? GlossaColors.redAction
                            : GlossaColors.blueNavy,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
              // The animated combat layer owns the hero and the enemy. The
              // static portraits are only used when no combat arena is
              // hosted, so a character is never rendered twice.
              if (battlefield != null)
                Positioned.fill(child: battlefield!)
              else ...[
                Positioned(
                  left: width * .10,
                  bottom: height * .18,
                  child: HeroAvatar(
                    heroIndex: heroIndex,
                    level: heroLevel,
                    size: spriteSize,
                    showBorder: false,
                    backgroundColor: Colors.transparent,
                    animateIdle: true,
                  ),
                ),
                Positioned(
                  right: width * .08,
                  bottom: height * .18,
                  child: enemy == null
                      ? SizedBox(width: spriteSize, height: spriteSize)
                      : LessonEnemyPortrait(enemy: enemy!, size: spriteSize),
                ),
              ],
              Positioned(
                left: 10,
                bottom: 8,
                child: _namePill(
                  '$heroName · Lv $heroLevel',
                  width: width * .34,
                ),
              ),
              Positioned(
                right: 10,
                bottom: 8,
                child: _namePill(enemy?.name ?? 'Enemy', width: width * .34),
              ),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          GestureDetector(
            onTap: onLeave,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: GlossaColors.white,
                shape: BoxShape.circle,
                border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
              ),
              child: const Icon(
                Icons.close_rounded,
                color: GlossaColors.blueNavy,
                size: 30,
              ),
            ),
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(child: _progressSegments()),
          const SizedBox(width: Spacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: GlossaColors.yellowPrimary,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: GlossaColors.blueNavy, width: 2),
            ),
            child: Text(
              rematch ? '½ XP' : '+$exerciseXp XP',
              style: GlossaTypography.labelSmall.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: Spacing.md),
      _arena(),
    ],
  );
}

/// Shared hero-versus-enemy panel shown at the top of every lesson exercise.
class LessonBattleIntroCard extends StatelessWidget {
  const LessonBattleIntroCard({
    super.key,
    required this.heroIndex,
    required this.heroLevel,
    required this.heroName,
    required this.enemy,
  });

  final int heroIndex;
  final int heroLevel;
  final String heroName;
  final LessonEnemy? enemy;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: Spacing.sm, vertical: 8),
    decoration: BoxDecoration(
      color: GlossaColors.yellowPrimary,
      borderRadius: BorderRadius.circular(Spacing.cardRadius),
      border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
      boxShadow: kLessonCardShadow,
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              HeroAvatar(
                heroIndex: heroIndex,
                level: heroLevel,
                size: 50,
                showBorder: false,
                backgroundColor: Colors.transparent,
                animateIdle: true,
              ),
              Text(
                heroName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlossaTypography.labelSmall,
              ),
            ],
          ),
        ),
        Text(
          'VS',
          style: GlossaTypography.headlineMedium.copyWith(
            color: GlossaColors.blueNavy,
            fontWeight: FontWeight.w900,
          ),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (enemy == null)
                const SizedBox(width: 50, height: 50)
              else
                LessonEnemyPortrait(enemy: enemy!, size: 50),
              Text(
                enemy?.name ?? 'Enemy',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GlossaTypography.labelSmall,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Top bar of the lesson screen: leave button, animated progress and XP.
class LessonTopBar extends StatelessWidget {
  const LessonTopBar({
    super.key,
    required this.progress,
    required this.earnedXp,
    required this.onLeave,
  });

  final double progress;
  final int earnedXp;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(
          onTap: onLeave,
          child: const Icon(
            Icons.close_rounded,
            color: GlossaColors.blueNavy,
            size: 26,
          ),
        ),
        const SizedBox(width: Spacing.sm),
        Expanded(child: LessonProgressBar(progress: progress)),
        const SizedBox(width: Spacing.sm),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: GlossaColors.yellowPrimary,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: GlossaColors.blueNavy, width: 1.5),
          ),
          child: Text(
            '+$earnedXp XP',
            style: GlossaTypography.labelSmall.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

/// Shared exercise layout: scrollable content on top, and the feedback +
/// Check/Continue action zone anchored above the bottom safe area.
class LessonExerciseScaffold extends StatelessWidget {
  const LessonExerciseScaffold({
    super.key,
    required this.content,
    this.actionButton,
    this.feedback,
    this.actionError,
  });

  final Widget content;
  final GlossaButton? actionButton;
  final Widget? feedback;
  final String? actionError;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Cap the feedback zone so long corrective answers can never push
        // the anchored button off-screen on short viewports; the banner
        // scrolls within its cap instead.
        final feedbackCap = constraints.maxHeight * 0.55;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: Spacing.md),
                child: content,
              ),
            ),
            AnimatedSize(
              duration: GlossaMotion.selection,
              curve: GlossaMotion.snappy,
              alignment: Alignment.topCenter,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (actionError != null) ...[
                    Text(actionError!, style: GlossaTypography.bodySmall),
                    const SizedBox(height: Spacing.xs),
                  ],
                  if (feedback != null)
                    ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: feedbackCap),
                      child: SingleChildScrollView(child: feedback!),
                    ),
                  if (feedback != null) const SizedBox(height: Spacing.sm),
                ],
              ),
            ),
            if (actionButton != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(
                    top: Spacing.xs,
                    bottom: Spacing.sm,
                  ),
                  child: actionButton!,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Selectable answer card shared by lesson exercise formats.
class LessonAnswerCard extends StatefulWidget {
  const LessonAnswerCard({
    super.key,
    required this.option,
    required this.selected,
    this.ghost = false,
    this.correct = false,
    this.wrong = false,
    this.disabled = false,
    this.showBadge = true,
    this.showRomanization = true,
    this.showMeaning = true,
    required this.onTap,
  });

  final AnswerOption option;
  final bool selected;
  final bool ghost;
  final bool correct;
  final bool wrong;
  final bool disabled;
  final bool showBadge;
  final bool showRomanization;
  final bool showMeaning;
  final VoidCallback onTap;

  @override
  State<LessonAnswerCard> createState() => _LessonAnswerCardState();
}

class _LessonAnswerCardState extends State<LessonAnswerCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = GlossaMotion.shouldReduceMotion(context);
    final stateColor = widget.wrong
        ? GlossaColors.redAction
        : GlossaColors.blueNavy;
    final background = widget.wrong
        ? GlossaColors.redAction
        : widget.correct
        ? GlossaColors.blueDeep
        : widget.selected
        ? GlossaColors.yellowPrimary
        : GlossaColors.white;
    final foreground = widget.wrong
        ? GlossaColors.white
        : widget.correct
        ? GlossaColors.yellowPrimary
        : widget.selected
        ? GlossaColors.textDark
        : GlossaColors.blueNavy;
    final showResultBadge =
        widget.showBadge && (widget.correct || widget.wrong);

    return GestureDetector(
      onTapDown: widget.disabled || widget.ghost
          ? null
          : (_) {
              if (!reduceMotion) setState(() => _pressed = true);
            },
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.disabled || widget.ghost ? null : widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1,
        duration: GlossaMotion.buttonPress,
        curve: GlossaMotion.snappy,
        child: AnimatedContainer(
          duration: GlossaMotion.selection,
          curve: GlossaMotion.snappy,
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.sm,
            vertical: Spacing.sm,
          ),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(Spacing.cardRadius),
            border: Border.all(color: stateColor, width: 2.5),
            boxShadow: kLessonCardShadow,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: EdgeInsets.only(right: showResultBadge ? 24 : 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (SimpleIllustration.supports(widget.option.imageKey))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: SimpleIllustration(
                          imageKey: widget.option.imageKey!,
                          size: 60,
                        ),
                      ),
                    Text(
                      widget.option.text,
                      textAlign: TextAlign.center,
                      softWrap: true,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: widget.option.isDevanagari
                          ? GlossaTypography.devanagariSmall.copyWith(
                              color: foreground,
                            )
                          : GlossaTypography.labelMedium.copyWith(
                              color: foreground,
                            ),
                    ),
                    if (widget.showRomanization &&
                        widget.option.isDevanagari &&
                        widget.option.romanization != null)
                      Text(
                        widget.option.romanization!,
                        textAlign: TextAlign.center,
                        softWrap: true,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GlossaTypography.bodySmall.copyWith(
                          color: foreground,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    if (widget.showMeaning &&
                        widget.option.meaning != null &&
                        widget.option.meaning!.isNotEmpty)
                      Text(
                        widget.option.meaning!,
                        textAlign: TextAlign.center,
                        style: GlossaTypography.bodySmall.copyWith(
                          color: foreground,
                        ),
                      ),
                  ],
                ),
              ),
              if (showResultBadge)
                Positioned(
                  right: 0,
                  child: Icon(
                    widget.correct
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    size: 18,
                    color: foreground,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Green confirmation for correct answers and a red corrective banner that
/// always shows the right answer for mistakes.
class LessonFeedbackBanner extends StatelessWidget {
  const LessonFeedbackBanner({
    super.key,
    required this.correct,
    this.title,
    this.answer,
    this.mistakeNote,
    this.answerNewariOnly = false,
    this.warning = false,
  });

  final bool correct;
  final String? title;
  final Map<String, dynamic>? answer;
  final String? mistakeNote;
  final bool answerNewariOnly;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final pairs = answer?['pairs'] as List? ?? const [];
    final imageKey = answer?['image_key'] as String?;
    final feedbackColor = correct
        ? GlossaColors.successGreen
        : warning
        ? const Color(0xFFF28C00)
        : GlossaColors.redAction;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: feedbackColor.withValues(alpha: correct ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(Spacing.cardRadius),
        border: Border.all(color: feedbackColor, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                correct
                    ? Icons.emoji_events_rounded
                    : Icons.info_outline_rounded,
                size: 20,
                color: feedbackColor,
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Text(
                  title ?? (correct ? 'Correct!' : 'The correct answer:'),
                  softWrap: true,
                  style: GlossaTypography.headlineSmall.copyWith(
                    color: correct
                        ? GlossaColors.streakGreen
                        : warning
                        ? const Color(0xFF9A5500)
                        : GlossaColors.errorRed,
                  ),
                ),
              ),
            ],
          ),
          if (mistakeNote != null && !correct) ...[
            const SizedBox(height: 2),
            Text(
              mistakeNote!,
              softWrap: true,
              style: GlossaTypography.bodySmall,
            ),
          ],
          if (answer != null && pairs.isEmpty) ...[
            const SizedBox(height: Spacing.sm),
            if (!answerNewariOnly && SimpleIllustration.supports(imageKey))
              SimpleIllustration(imageKey: imageKey!, size: 56),
            Text(
              answer!['newari']?.toString() ?? '',
              softWrap: true,
              style: GlossaTypography.devanagariMedium,
            ),
            if (!answerNewariOnly && answer!['romanization'] is String)
              Text(
                answer!['romanization'] as String,
                softWrap: true,
                style: GlossaTypography.bodySmall.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            if (!answerNewariOnly)
              Text(answer!['english']?.toString() ?? '', softWrap: true),
          ],
          for (final pair in pairs)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${pair['newari']} (${pair['romanization']}) — ${pair['english']}',
                softWrap: true,
                style: GlossaTypography.bodyMedium,
              ),
            ),
        ],
      ),
    );
  }
}
