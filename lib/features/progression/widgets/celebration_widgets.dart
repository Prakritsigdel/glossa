import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/features/lessons/widgets/victory_asset_registry.dart';

/// Counts up to a backend-committed value without awarding anything locally.
class AnimatedCountingText extends StatelessWidget {
  const AnimatedCountingText({
    super.key,
    required this.value,
    this.prefix = '',
    this.style,
  });

  final int value;
  final String prefix;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: GlossaMotion.duration(context, GlossaMotion.xpFill),
      curve: Curves.easeOutCubic,
      builder: (context, animatedValue, _) => Text(
        '$prefix$animatedValue',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}

/// Compact level-up banner for the approved results layout.
class LevelUpBanner extends StatelessWidget {
  const LevelUpBanner({super.key, required this.newLevel});

  final int newLevel;

  @override
  Widget build(BuildContext context) {
    final reduced = GlossaMotion.shouldReduceMotion(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : .94, end: 1),
      duration: GlossaMotion.duration(context, GlossaMotion.celebration),
      curve: Curves.easeOutCubic,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child!),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        decoration: BoxDecoration(
          color: GlossaColors.yellowPrimary,
          borderRadius: BorderRadius.circular(Spacing.cardRadius),
          border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
          boxShadow: const [GlossaColors.hardCardShadow],
        ),
        child: Text(
          'LEVEL UP! You reached level $newLevel',
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: GlossaTypography.labelLarge.copyWith(
            color: GlossaColors.blueNavy,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

/// Milestone labels already supported by the attempt/profile contract.
class MilestoneBadges extends StatelessWidget {
  const MilestoneBadges({super.key, required this.labels});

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
            color: GlossaColors.yellowPrimary,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GlossaColors.blueNavy, width: 2),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GlossaTypography.labelSmall.copyWith(
              color: GlossaColors.blueNavy,
              fontWeight: FontWeight.w900,
              letterSpacing: 0,
            ),
          ),
        ),
    ],
  );
}

/// The selected victory composition, with a level-correct static fallback.
class VictoryHeroArt extends StatelessWidget {
  const VictoryHeroArt({
    super.key,
    required this.heroIndex,
    required this.heroLevel,
    this.heroClassName,
    this.size = 120,
  });

  final int heroIndex;
  final int heroLevel;
  final String? heroClassName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = HeroVictoryAssetRegistry.resolve(
      heroClassName: heroClassName,
      heroIndex: heroIndex,
      heroLevel: heroLevel,
    );
    if (GlossaMotion.shouldReduceMotion(context) ||
        !asset.hasAnimatedAsset) {
      return HeroAvatar(
        heroIndex: heroIndex,
        level: heroLevel,
        size: size,
        showBorder: false,
        backgroundColor: Colors.transparent,
      );
    }
    return Lottie.asset(
      asset.assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      repeat: false,
      errorBuilder: (context, error, stackTrace) => HeroAvatar(
        heroIndex: heroIndex,
        level: heroLevel,
        size: size,
        showBorder: false,
        backgroundColor: Colors.transparent,
      ),
    );
  }
}
