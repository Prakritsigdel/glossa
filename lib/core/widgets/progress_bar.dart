import 'package:flutter/material.dart';

import '../../app/theme/glossa_colors.dart';
import '../motion/glossa_motion.dart';

/// Segmented progress bar with colored filled blocks (used in loading screens).
class SegmentedProgressBar extends StatelessWidget {
  final double progress; // 0.0 to 1.0
  final double height;
  final int segments;
  final double gap;

  const SegmentedProgressBar({
    super.key,
    required this.progress,
    this.height = 28,
    this.segments = 10,
    this.gap = 8,
  });

  @override
  Widget build(BuildContext context) {
    final value = progress.clamp(0.0, 1.0) * segments;
    return Row(
      children: List.generate(segments, (index) {
        final segmentProgress = (value - index).clamp(0.0, 1.0);
        return Expanded(
          child: Container(
            height: height,
            margin: EdgeInsets.only(right: index == segments - 1 ? 0 : gap),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: GlossaColors.blueNavy,
              borderRadius: BorderRadius.circular(6),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: GlossaColors.loadingSegmentEmpty),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: segmentProgress,
                    child: const ColoredBox(color: GlossaColors.redAction),
                  ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Linear XP/lesson progress bar with rounded ends.
/// Smoothly animates fill changes over [GlossaMotion.xpFill].
class GlossaProgressBar extends StatelessWidget {
  final double progress; // 0.0 to 1.0
  final double height;
  final Duration animationDuration;

  const GlossaProgressBar({
    super.key,
    required this.progress,
    this.height = 18,
    this.animationDuration = GlossaMotion.xpFill,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = GlossaMotion.shouldReduceMotion(context);
    final target = progress.clamp(0.0, 1.0);

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: GlossaColors.progressTrack,
        border: Border.all(color: GlossaColors.blueNavy, width: 2),
        borderRadius: BorderRadius.circular(height / 1),
      ),
      padding: const EdgeInsets.all(2),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.0, end: target),
          duration: reduceMotion ? Duration.zero : animationDuration,
          curve: GlossaMotion.progress,
          builder: (context, animValue, _) {
            return FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: animValue.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: GlossaColors.redAction,
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Two-tone progress bar used in lesson header (red filled / blue track).
class LessonProgressBar extends StatelessWidget {
  final double progress;

  const LessonProgressBar({super.key, required this.progress});

  @override
  Widget build(BuildContext context) {
    return GlossaProgressBar(
      progress: progress,
      height: 16,
      animationDuration: const Duration(milliseconds: 350),
    );
  }
}

/// XP progress with the amount required for the next level beside the bar.
class XpProgressBar extends StatelessWidget {
  const XpProgressBar({
    super.key,
    required this.currentXP,
    required this.maxXP,
    this.height = 18,
    this.labelColor = GlossaColors.textDark,
  });

  final int currentXP;
  final int maxXP;
  final double height;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    final safeMax = maxXP > 0 ? maxXP : 1;
    final safeCurrent = currentXP.clamp(0, safeMax);
    return Row(
      children: [
        Expanded(
          child: GlossaProgressBar(
            progress: safeCurrent / safeMax,
            height: height,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$safeCurrent / $maxXP XP',
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: labelColor, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}
