/// Asset path constants.
abstract final class AssetPaths {
  static const String _branding = 'assets/branding';
  static const String _characters = 'assets/characters';
  static const String _combatAnimations = 'assets/combat_animations';
  static const String _combatEffects = 'assets/combat_effects';
  static const String _enemies = 'assets/enemies';
  static const String _heroAnimations = 'assets/hero_animations';

  // Branding
  static const String logo = '$_branding/glossa_logo.png';

  // Characters
  static const String heroBoyLv1 = '$_characters/hero_boy_lv1.png';
  static const String heroBoyLv3 = '$_characters/hero_boy_lv3.png';
  static const String heroBoyLv5 = '$_characters/hero_boy_lv5.png';
  static const String heroBoyLv10 = '$_characters/hero_boy_lv10.png';
  static const String heroGirlLv1 = '$_characters/hero_girl_lv1.png';
  static const String heroGirlLv3 = '$_characters/hero_girl_lv3.png';
  static const String heroGirlLv5 = '$_characters/hero_girl_lv5.png';
  static const String heroGirlLv10 = '$_characters/Character girl Lv10.png';

  // Frame-based battle animations
  static const String travelerAttackSheet =
      '$_combatAnimations/traveler_attack.png';
  static const String travelerAttackMetadata =
      '$_combatAnimations/traveler_attack.json';
  static const String travelerHurtSheet =
      '$_combatAnimations/traveler_hurt.png';
  static const String travelerHurtMetadata =
      '$_combatAnimations/traveler_hurt.json';
  static const String slimeAttackSheet = '$_combatAnimations/slime_attack.png';
  static const String slimeAttackMetadata =
      '$_combatAnimations/slime_attack.json';
  static const String slimeHurtSheet = '$_combatAnimations/slime_hurt.png';
  static const String slimeHurtMetadata = '$_combatAnimations/slime_hurt.json';

  /// Runtime sprite sheet for a combat character clip.
  ///
  /// The clip id is the stable key used by the combat animation registry
  /// (for example `bone_skeleton_attack` or `female_sage_hurt`).
  static String combatSheet(String clipId) => '$_combatAnimations/$clipId.png';

  /// Runtime metadata for a combat character clip.
  static String combatMetadata(String clipId) =>
      '$_combatAnimations/$clipId.json';

  /// Runtime sprite sheet for a reusable combat effect clip.
  static String combatEffectSheet(String effectId) =>
      '$_combatEffects/$effectId.png';

  /// Runtime metadata for a reusable combat effect clip.
  static String combatEffectMetadata(String effectId) =>
      '$_combatEffects/$effectId.json';

  static const String greenSlime = '$_enemies/Enemy Green Slime.png';
  static const String grumpyGoblin = '$_enemies/Enemy Grumpy Goblin.png';
  static const String cyclops = '$_enemies/Enemy Cyclops.png';
  static const String webSpider = '$_enemies/Enemy Web Spider.png';
  static const String nightBat = '$_enemies/Enemy Night Bat.png';
  static const String minotaur = '$_enemies/Enemy Minotaur.png';
  static const String boneSkeleton = '$_enemies/Enemy Bone Skeleton.png';
  static const String redMushroom = '$_enemies/Enemy Red Mushroom.png';
  static const String medusa = '$_enemies/Enemy Medusa.png';
  static const String hungryRat = '$_enemies/Enemy Hungry Rat.png';
  static const String greedyGhost = '$_enemies/Enemy Greedy Ghost.png';
  static const String hydra = '$_enemies/Enemy Hydra.png';
  static const String sandScorpion = '$_enemies/Enemy Sand Scorpion.png';
  static const String littleImp = '$_enemies/Enemy Little Imp.png';
  static const String fogTitan = '$_enemies/Enemy Fog Titan.png';

  // Hero victory celebrations
  static const String travelerBoyVictory =
      '$_heroAnimations/Pixel_Art_RPG_Character_Animations_v2.json';
  static const String travelerGirlVictory =
      '$_heroAnimations/Fantasy_Traveler_Victory_Pose_v2.json';
  static const String speakerBoyVictory =
      '$_heroAnimations/male fantasy RPG Speaker.json';
  static const String speakerGirlVictory =
      '$_heroAnimations/Fantasy_Speaker_Victory_Animation_v1.json';
  static const String guardianBoyVictory =
      '$_heroAnimations/Guardian_Victory_Spear_Toss_v1.json';
  static const String guardianGirlVictory =
      '$_heroAnimations/Guardian_Victory_Pixel_Art_v1.json';
  static const String sageBoyVictory =
      '$_heroAnimations/Sage_Victory_Jump_Staff_Burst_v1.json';
  static const String sageGirlVictory =
      '$_heroAnimations/Fantasy_Sage_Victory_Animation_v1.json';
}
