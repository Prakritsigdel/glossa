/// Stable identifiers for every combat character.
///
/// The identifiers never change with the display name, the lesson number or
/// the artwork file, so the battle engine can resolve a character without
/// comparing human readable strings.
abstract final class CombatCharacterIds {
  // Heroes (8 variants).
  static const String maleTraveler = 'male_traveler';
  static const String femaleTraveler = 'female_traveler';
  static const String maleSpeaker = 'male_speaker';
  static const String femaleSpeaker = 'female_speaker';
  static const String maleGuardian = 'male_guardian';
  static const String femaleGuardian = 'female_guardian';
  static const String maleSage = 'male_sage';
  static const String femaleSage = 'female_sage';

  // Enemies (15).
  static const String greenSlime = 'green_slime';
  static const String redMushroom = 'red_mushroom';
  static const String hungryRat = 'hungry_rat';
  static const String grumpyGoblin = 'grumpy_goblin';
  static const String boneSkeleton = 'bone_skeleton';
  static const String greedyGhost = 'greedy_ghost';
  static const String nightBat = 'night_bat';
  static const String littleImp = 'little_imp';
  static const String webSpider = 'web_spider';
  static const String sandScorpion = 'sand_scorpion';
  static const String medusa = 'medusa';
  static const String minotaur = 'minotaur';
  static const String cyclops = 'cyclops';
  static const String hydra = 'hydra';
  static const String fogTitan = 'fog_titan';
}
