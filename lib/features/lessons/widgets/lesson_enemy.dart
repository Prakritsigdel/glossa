import 'package:flutter/material.dart';

import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/assets.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/widgets/progress_bar.dart';

/// Enemy placement follows assets/enemies/Enemies_sheet.png for the v2
/// curriculum: four regular encounters and one checkpoint boss per
/// five-lesson unit, capped by the final boss in the last lesson.
///
/// Boss and final-boss roles are curriculum-driven: callers pass the
/// lesson's `is_checkpoint` / `is_capstone` flags to [forLesson] instead of
/// relying on hardcoded lesson numbers.
class LessonEnemy {
  const LessonEnemy({
    required this.name,
    required this.asset,
    this.isBoss = false,
    this.isFinalBoss = false,
  });

  final String name;
  final String asset;
  final bool isBoss;
  final bool isFinalBoss;

  static const Map<String, LessonEnemy> byLessonId = {
    // Unit 1 — Greetings.
    'L01': LessonEnemy(name: 'Green Slime', asset: AssetPaths.greenSlime),
    'L02': LessonEnemy(name: 'Grumpy Goblin', asset: AssetPaths.grumpyGoblin),
    'L03': LessonEnemy(name: 'Web Spider', asset: AssetPaths.webSpider),
    'L04': LessonEnemy(name: 'Night Bat', asset: AssetPaths.nightBat),
    'L05': LessonEnemy(name: 'Cyclops', asset: AssetPaths.cyclops),
    // Unit 2 — Family.
    'L06': LessonEnemy(name: 'Bone Skeleton', asset: AssetPaths.boneSkeleton),
    'L07': LessonEnemy(name: 'Red Mushroom', asset: AssetPaths.redMushroom),
    'L08': LessonEnemy(name: 'Hungry Rat', asset: AssetPaths.hungryRat),
    'L09': LessonEnemy(name: 'Greedy Ghost', asset: AssetPaths.greedyGhost),
    'L10': LessonEnemy(name: 'Minotaur', asset: AssetPaths.minotaur),
    // Unit 3 — Numbers & Colors.
    'L11': LessonEnemy(name: 'Sand Scorpion', asset: AssetPaths.sandScorpion),
    'L12': LessonEnemy(name: 'Little Imp', asset: AssetPaths.littleImp),
    'L13': LessonEnemy(name: 'Green Slime', asset: AssetPaths.greenSlime),
    'L14': LessonEnemy(name: 'Grumpy Goblin', asset: AssetPaths.grumpyGoblin),
    'L15': LessonEnemy(name: 'Medusa', asset: AssetPaths.medusa),
    // Unit 4 — Food & Drinks.
    'L16': LessonEnemy(name: 'Web Spider', asset: AssetPaths.webSpider),
    'L17': LessonEnemy(name: 'Night Bat', asset: AssetPaths.nightBat),
    'L18': LessonEnemy(name: 'Bone Skeleton', asset: AssetPaths.boneSkeleton),
    'L19': LessonEnemy(name: 'Red Mushroom', asset: AssetPaths.redMushroom),
    'L20': LessonEnemy(name: 'Hydra', asset: AssetPaths.hydra),
    // Unit 5 — Home & Routines.
    'L21': LessonEnemy(name: 'Hungry Rat', asset: AssetPaths.hungryRat),
    'L22': LessonEnemy(name: 'Greedy Ghost', asset: AssetPaths.greedyGhost),
    'L23': LessonEnemy(name: 'Sand Scorpion', asset: AssetPaths.sandScorpion),
    'L24': LessonEnemy(name: 'Little Imp', asset: AssetPaths.littleImp),
    'L25': LessonEnemy(name: 'Fog Titan', asset: AssetPaths.fogTitan),
  };

  /// Returns the enemy for [lessonId], promoting it to a boss encounter when
  /// the curriculum marks the lesson as a checkpoint, and to the final boss
  /// when it is the capstone.
  static LessonEnemy? forLesson(
    String? lessonId, {
    bool isCheckpoint = false,
    bool isCapstone = false,
  }) {
    final base = byLessonId[lessonId];
    if (base == null) return null;
    if (!isCheckpoint && !isCapstone) return base;
    return LessonEnemy(
      name: base.name,
      asset: base.asset,
      isBoss: isCheckpoint || isCapstone,
      isFinalBoss: isCapstone,
    );
  }
}

class LessonEnemyPortrait extends StatelessWidget {
  const LessonEnemyPortrait({super.key, required this.enemy, this.size = 80});

  final LessonEnemy enemy;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    enemy.asset,
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
    semanticLabel: enemy.name,
  );
}

/// Shows the current lesson's enemy and its exercise based health.
class LessonEnemyStatus extends StatelessWidget {
  const LessonEnemyStatus({
    super.key,
    required this.enemy,
    required this.totalExercises,
    required this.correctAnswers,
  });

  final LessonEnemy enemy;
  final int totalExercises;
  final int correctAnswers;

  @override
  Widget build(BuildContext context) {
    final maxHp = totalExercises <= 0 ? 1 : totalExercises;
    final hp = (maxHp - correctAnswers).clamp(0, maxHp);
    return Container(
      margin: const EdgeInsets.only(bottom: Spacing.sm),
      padding: const EdgeInsets.symmetric(horizontal: Spacing.sm, vertical: 4),
      decoration: BoxDecoration(
        color: enemy.isBoss ? const Color(0xFFFFF0D8) : Colors.white,
        border: Border.all(color: GlossaColors.blueNavy, width: 1.5),
        borderRadius: BorderRadius.circular(Spacing.cardRadius),
        boxShadow: const [GlossaColors.hardCardShadow],
      ),
      child: Row(
        children: [
          LessonEnemyPortrait(enemy: enemy, size: 54),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${enemy.name}${enemy.isFinalBoss
                      ? ' · Final Boss'
                      : enemy.isBoss
                      ? ' · Boss'
                      : ''}',
                  style: GlossaTypography.headlineSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text('HP $hp / $maxHp', style: GlossaTypography.bodySmall),
                const SizedBox(height: 4),
                GlossaProgressBar(progress: hp / maxHp, height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
