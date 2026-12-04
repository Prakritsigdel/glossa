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

/// Compact battle arena: hero and enemy sprites face each other across an
/// open middle zone reserved for future attack animations. The enemy HP bar
/// drains as exercises are answered correctly, and the lesson status label
/// sits in the middle so no vertical space is wasted.
class LessonBattleArena extends StatelessWidget {
  const LessonBattleArena({
    super.key,
    required this.heroIndex,
    required this.heroLevel,
    required this.enemy,
    required this.totalExercises,
    required this.correctAnswers,
    this.statusLabel,
    this.reviewingMistakes = false,
  });

  final int heroIndex;
  final int heroLevel;
  final LessonEnemy? enemy;
  final int totalExercises;
  final int correctAnswers;
  final String? statusLabel;
  final bool reviewingMistakes;

  @override
  Widget build(BuildContext context) {
    final maxHp = totalExercises <= 0 ? 1 : totalExercises;
    final enemyHp = (maxHp - correctAnswers).clamp(0, maxHp);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        HeroAvatar(
          heroIndex: heroIndex,
          level: heroLevel,
          size: 60,
          showBorder: false,
          showShadow: true,
          animateIdle: true,
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (statusLabel != null)
                  Text(
                    statusLabel!,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GlossaTypography.bodySmall.copyWith(
                      color: reviewingMistakes
                          ? GlossaColors.redAction
                          : GlossaColors.textSubtle,
                      fontWeight: reviewingMistakes ? FontWeight.w800 : null,
                    ),
                  )
                else
                  Text(
                    'VS',
                    style: GlossaTypography.headlineSmall.copyWith(
                      color: GlossaColors.textSubtle,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                // Reserved space for the upcoming attack animations.
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (enemy == null)
              const SizedBox(width: 60, height: 60)
            else
              LessonEnemyPortrait(enemy: enemy!, size: 60),
            const SizedBox(height: 4),
            SizedBox(
              width: 60,
              child: GlossaProgressBar(
                progress: 1 - enemyHp / maxHp,
                height: 8,
                animationDuration: GlossaMotion.selection,
              ),
            ),
          ],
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
    required this.onTap,
  });

  final AnswerOption option;
  final bool selected;
  final bool ghost;
  final bool correct;
  final bool wrong;
  final bool disabled;
  final bool showBadge;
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
                    if (widget.option.isDevanagari &&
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
                    if (widget.option.meaning != null &&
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
  });

  final bool correct;
  final String? title;
  final Map<String, dynamic>? answer;
  final String? mistakeNote;
  final bool answerNewariOnly;

  @override
  Widget build(BuildContext context) {
    final pairs = answer?['pairs'] as List? ?? const [];
    final imageKey = answer?['image_key'] as String?;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: correct
            ? GlossaColors.successGreen.withValues(alpha: 0.18)
            : GlossaColors.redAction.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Spacing.cardRadius),
        border: Border.all(
          color: correct ? GlossaColors.successGreen : GlossaColors.redAction,
          width: 2,
        ),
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
                color: correct
                    ? GlossaColors.successGreen
                    : GlossaColors.redAction,
              ),
              const SizedBox(width: Spacing.xs),
              Expanded(
                child: Text(
                  title ?? (correct ? 'Correct!' : 'The correct answer:'),
                  softWrap: true,
                  style: GlossaTypography.headlineSmall.copyWith(
                    color: correct
                        ? GlossaColors.streakGreen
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
