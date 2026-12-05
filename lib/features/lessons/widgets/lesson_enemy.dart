import 'package:flutter/material.dart';

import 'package:glossa_app/core/constants/assets.dart';
import 'package:glossa_app/features/lessons/widgets/combat_character_ids.dart';

/// Enemy placement follows assets/enemies/Enemies_sheet.png for the v2
/// curriculum: four regular encounters and one checkpoint boss per
/// five-lesson unit, capped by the final boss in the last lesson.
///
/// Boss and final-boss roles are curriculum-driven: callers pass the
/// lesson's `is_checkpoint` / `is_capstone` flags to [forLesson] instead of
/// relying on hardcoded lesson numbers.
class LessonEnemy {
  const LessonEnemy({
    required this.id,
    required this.name,
    required this.asset,
    this.isBoss = false,
    this.isFinalBoss = false,
  });

  /// Stable identity of the enemy.
  ///
  /// The id never changes with the display name, the lesson number or the
  /// artwork file, so the combat registry can resolve the matching
  /// animations without comparing display names.
  final String id;

  final String name;
  final String asset;
  final bool isBoss;
  final bool isFinalBoss;

  static const Map<String, LessonEnemy> byLessonId = {
    // Unit 1 ΓÇö Greetings.
    'L01': LessonEnemy(
      id: CombatCharacterIds.greenSlime,
      name: 'Green Slime',
      asset: AssetPaths.greenSlime,
    ),
    'L02': LessonEnemy(
      id: CombatCharacterIds.greenSlime,
      name: 'Green Slime',
      asset: AssetPaths.greenSlime,
    ),
    'L03': LessonEnemy(
      id: CombatCharacterIds.webSpider,
      name: 'Web Spider',
      asset: AssetPaths.webSpider,
    ),
    'L04': LessonEnemy(
      id: CombatCharacterIds.nightBat,
      name: 'Night Bat',
      asset: AssetPaths.nightBat,
    ),
    'L05': LessonEnemy(
      id: CombatCharacterIds.cyclops,
      name: 'Cyclops',
      asset: AssetPaths.cyclops,
    ),
    // Unit 2 ΓÇö Family.
    'L06': LessonEnemy(
      id: CombatCharacterIds.boneSkeleton,
      name: 'Bone Skeleton',
      asset: AssetPaths.boneSkeleton,
    ),
    'L07': LessonEnemy(
      id: CombatCharacterIds.boneSkeleton,
      name: 'Bone Skeleton',
      asset: AssetPaths.boneSkeleton,
    ),
    'L08': LessonEnemy(
      id: CombatCharacterIds.hungryRat,
      name: 'Hungry Rat',
      asset: AssetPaths.hungryRat,
    ),
    'L09': LessonEnemy(
      id: CombatCharacterIds.greedyGhost,
      name: 'Greedy Ghost',
      asset: AssetPaths.greedyGhost,
    ),
    'L10': LessonEnemy(
      id: CombatCharacterIds.minotaur,
      name: 'Minotaur',
      asset: AssetPaths.minotaur,
    ),
    // Unit 3 ΓÇö Numbers & Colors.
    'L11': LessonEnemy(
      id: CombatCharacterIds.sandScorpion,
      name: 'Sand Scorpion',
      asset: AssetPaths.sandScorpion,
    ),
    'L12': LessonEnemy(
      id: CombatCharacterIds.sandScorpion,
      name: 'Sand Scorpion',
      asset: AssetPaths.sandScorpion,
    ),
    'L13': LessonEnemy(
      id: CombatCharacterIds.greenSlime,
      name: 'Green Slime',
      asset: AssetPaths.greenSlime,
    ),
    'L14': LessonEnemy(
      id: CombatCharacterIds.grumpyGoblin,
      name: 'Grumpy Goblin',
      asset: AssetPaths.grumpyGoblin,
    ),
    'L15': LessonEnemy(
      id: CombatCharacterIds.medusa,
      name: 'Medusa',
      asset: AssetPaths.medusa,
    ),
    // Unit 4 ΓÇö Food & Drinks.
    'L16': LessonEnemy(
      id: CombatCharacterIds.webSpider,
      name: 'Web Spider',
      asset: AssetPaths.webSpider,
    ),
    'L17': LessonEnemy(
      id: CombatCharacterIds.webSpider,
      name: 'Web Spider',
      asset: AssetPaths.webSpider,
    ),
    'L18': LessonEnemy(
      id: CombatCharacterIds.boneSkeleton,
      name: 'Bone Skeleton',
      asset: AssetPaths.boneSkeleton,
    ),
    'L19': LessonEnemy(
      id: CombatCharacterIds.redMushroom,
      name: 'Red Mushroom',
      asset: AssetPaths.redMushroom,
    ),
    'L20': LessonEnemy(
      id: CombatCharacterIds.hydra,
      name: 'Hydra',
      asset: AssetPaths.hydra,
    ),
    // Unit 5 ΓÇö Home & Routines.
    'L21': LessonEnemy(
      id: CombatCharacterIds.hungryRat,
      name: 'Hungry Rat',
      asset: AssetPaths.hungryRat,
    ),
    'L22': LessonEnemy(
      id: CombatCharacterIds.hungryRat,
      name: 'Hungry Rat',
      asset: AssetPaths.hungryRat,
    ),
    'L23': LessonEnemy(
      id: CombatCharacterIds.sandScorpion,
      name: 'Sand Scorpion',
      asset: AssetPaths.sandScorpion,
    ),
    'L24': LessonEnemy(
      id: CombatCharacterIds.littleImp,
      name: 'Little Imp',
      asset: AssetPaths.littleImp,
    ),
    'L25': LessonEnemy(
      id: CombatCharacterIds.fogTitan,
      name: 'Fog Titan',
      asset: AssetPaths.fogTitan,
    ),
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
      id: base.id,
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
