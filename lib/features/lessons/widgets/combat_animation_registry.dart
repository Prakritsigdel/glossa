import 'package:flutter/widgets.dart';

import 'package:glossa_app/core/constants/assets.dart';
import 'package:glossa_app/features/lessons/widgets/combat_character_ids.dart';
import 'package:glossa_app/features/lessons/widgets/combat_choreography.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';

export 'package:glossa_app/features/lessons/widgets/combat_character_ids.dart';

/// Which way a character looks on the battlefield.
enum CombatFacing {
  /// The hero stands on the left and looks to the right.
  right,

  /// The enemy stands on the right and looks to the left.
  left,
}

/// What a reusable combat effect clip is used for.
enum CombatEffectKind {
  /// A trail of dust on the ground.
  groundTrail,

  /// A travelling projectile.
  projectile,

  /// A burst that appears at the contact point.
  burst,

  /// A swing arc drawn over the attacker.
  arc,
}

/// A reusable combat effect clip from `assets/combat_effects/`.
class CombatEffectDefinition {
  const CombatEffectDefinition({
    required this.id,
    required this.kind,
    required this.scale,
  });

  /// Stable effect id, e.g. `impact_burst`.
  final String id;

  /// How the effect is used by the choreography.
  final CombatEffectKind kind;

  /// Size of the (square) effect box relative to the character stage height.
  ///
  /// The supplied effect frames are 64x64 canvases, so a square box keeps
  /// the artwork undistorted while still scaling with the battlefield.
  final double scale;

  /// Asset path of the packed sprite sheet.
  String get spriteAsset => AssetPaths.combatEffectSheet(id);

  /// Asset path of the JSON metadata describing the frames.
  String get metadataAsset => AssetPaths.combatEffectMetadata(id);
}

/// A fully resolved combat character.
///
/// Everything the battle engine needs to animate a character lives here:
/// identity, clips, idle artwork, archetype, effects, ground anchor and
/// facing. Adding a new character means adding one entry (plus its assets).
class CombatCharacterDefinition {
  const CombatCharacterDefinition({
    required this.id,
    required this.displayName,
    required this.attack,
    required this.hurt,
    required this.idleAsset,
    required this.archetype,
    required this.facing,
    required this.clipCanvasSize,
    required this.clipBaseline,
    required this.idleCanvasSize,
    required this.idleBaseline,
  });

  /// Stable character id.
  final String id;

  /// Human readable name used for labels and semantics.
  final String displayName;

  /// The attack clip.
  final CombatMoveDefinition attack;

  /// The hurt (reaction) clip.
  final CombatMoveDefinition hurt;

  /// The original static artwork used as the safe fallback.
  final String idleAsset;

  /// How this character attacks.
  final CombatArchetypeDefinition archetype;

  /// Which way the character looks.
  final CombatFacing facing;

  /// Pixel size of the canvas used by the attack/hurt clips.
  final Size clipCanvasSize;

  /// Fraction of the clip canvas height where the ground line sits.
  ///
  /// This is the lowest ground line any of the character's clips reaches,
  /// measured from the opaque pixels of the supplied artwork. The exact line
  /// of the clip that is currently playing lives on the clip itself
  /// ([CombatMoveDefinition.groundBaseline]).
  final double clipBaseline;

  /// Pixel size of the original idle artwork.
  final Size idleCanvasSize;

  /// Fraction of the idle artwork height where the ground line sits.
  final double idleBaseline;

  /// Height multiplier for the idle artwork so its visible body matches the
  /// visible body of the animation clips (no idle/attack size pop).
  double get idleScale => idleCanvasSize.height / clipCanvasSize.height;

  /// Whether this character is a hero.
  bool get isHero => facing == CombatFacing.right;
}

/// The catalog of the eleven supplied combat effect clips.
abstract final class CombatEffects {
  static const CombatEffectDefinition dashDust = CombatEffectDefinition(
    id: 'dash_dust',
    kind: CombatEffectKind.groundTrail,
    scale: 0.55,
  );

  static const CombatEffectDefinition fireball = CombatEffectDefinition(
    id: 'fireball',
    kind: CombatEffectKind.projectile,
    scale: 0.32,
  );

  static const CombatEffectDefinition impactBurst = CombatEffectDefinition(
    id: 'impact_burst',
    kind: CombatEffectKind.burst,
    scale: 0.42,
  );

  static const CombatEffectDefinition landingDust = CombatEffectDefinition(
    id: 'landing_dust',
    kind: CombatEffectKind.groundTrail,
    scale: 0.62,
  );

  static const CombatEffectDefinition magicBeam = CombatEffectDefinition(
    id: 'magic_beam',
    kind: CombatEffectKind.projectile,
    scale: 0.8,
  );

  static const CombatEffectDefinition magicOrb = CombatEffectDefinition(
    id: 'magic_orb',
    kind: CombatEffectKind.projectile,
    scale: 0.32,
  );

  static const CombatEffectDefinition shockwave = CombatEffectDefinition(
    id: 'shockwave',
    kind: CombatEffectKind.burst,
    scale: 0.62,
  );

  static const CombatEffectDefinition spectralEnergy = CombatEffectDefinition(
    id: 'spectral_energy',
    kind: CombatEffectKind.projectile,
    scale: 0.32,
  );

  static const CombatEffectDefinition sporeCloud = CombatEffectDefinition(
    id: 'spore_cloud',
    kind: CombatEffectKind.projectile,
    scale: 0.5,
  );

  static const CombatEffectDefinition weaponSlash = CombatEffectDefinition(
    id: 'weapon_slash',
    kind: CombatEffectKind.arc,
    scale: 0.55,
  );

  static const CombatEffectDefinition webProjectile = CombatEffectDefinition(
    id: 'web_projectile',
    kind: CombatEffectKind.projectile,
    scale: 0.32,
  );

  /// Every effect by id.
  static const Map<String, CombatEffectDefinition> byId =
      <String, CombatEffectDefinition>{
        'dash_dust': dashDust,
        'fireball': fireball,
        'impact_burst': impactBurst,
        'landing_dust': landingDust,
        'magic_beam': magicBeam,
        'magic_orb': magicOrb,
        'shockwave': shockwave,
        'spectral_energy': spectralEnergy,
        'spore_cloud': sporeCloud,
        'weapon_slash': weaponSlash,
        'web_projectile': webProjectile,
      };
}

/// The centralized, data-driven combat animation registry.
///
/// Every hero variant, every enemy and every effect clip resolves through
/// this registry, so the battle engine itself stays free of per-character
/// special cases.
abstract final class CombatAnimationRegistry {
  static CombatMoveDefinition _move(
    String id,
    CombatMoveType type,
    double groundBaseline,
  ) => CombatMoveDefinition(
    id: id,
    spriteAsset: AssetPaths.combatSheet(id),
    metadataAsset: AssetPaths.combatMetadata(id),
    type: type,
    groundBaseline: groundBaseline,
  );

  // ─── Heroes ──────────────────────────────────────────────────────────────

  static final CombatCharacterDefinition maleTraveler =
      CombatCharacterDefinition(
        id: CombatCharacterIds.maleTraveler,
        displayName: 'Traveler',
        attack: _move('traveler_attack', CombatMoveType.melee, 211 / 238),
        hurt: _move('traveler_hurt', CombatMoveType.melee, 211 / 238),
        idleAsset: AssetPaths.heroBoyLv1,
        archetype: CombatArchetypes.travelerDash,
        facing: CombatFacing.right,
        clipCanvasSize: const Size(196, 238),
        clipBaseline: 211 / 238,
        idleCanvasSize: const Size(196, 238),
        idleBaseline: 211 / 238,
      );

  static final CombatCharacterDefinition femaleTraveler =
      CombatCharacterDefinition(
        id: CombatCharacterIds.femaleTraveler,
        displayName: 'Traveler',
        attack: _move(
          'female_traveler_attack',
          CombatMoveType.melee,
          211 / 238,
        ),
        hurt: _move('female_traveler_hurt', CombatMoveType.melee, 211 / 238),
        idleAsset: AssetPaths.heroGirlLv1,
        archetype: CombatArchetypes.travelerDash,
        facing: CombatFacing.right,
        clipCanvasSize: const Size(196, 238),
        clipBaseline: 211 / 238,
        idleCanvasSize: const Size(196, 238),
        idleBaseline: 211 / 238,
      );

  static final CombatCharacterDefinition maleSpeaker =
      CombatCharacterDefinition(
        id: CombatCharacterIds.maleSpeaker,
        displayName: 'Speaker',
        attack: _move(
          'male_speaker_attack',
          CombatMoveType.projectile,
          235 / 262,
        ),
        hurt: _move('male_speaker_hurt', CombatMoveType.projectile, 235 / 262),
        idleAsset: AssetPaths.heroBoyLv3,
        archetype: CombatArchetypes.speakerOrb,
        facing: CombatFacing.right,
        clipCanvasSize: const Size(244, 262),
        clipBaseline: 235 / 262,
        idleCanvasSize: const Size(196, 238),
        idleBaseline: 211 / 238,
      );

  static final CombatCharacterDefinition femaleSpeaker =
      CombatCharacterDefinition(
        id: CombatCharacterIds.femaleSpeaker,
        displayName: 'Speaker',
        attack: _move(
          'female_speaker_attack',
          CombatMoveType.projectile,
          235 / 262,
        ),
        hurt: _move(
          'female_speaker_hurt',
          CombatMoveType.projectile,
          235 / 262,
        ),
        idleAsset: AssetPaths.heroGirlLv3,
        archetype: CombatArchetypes.speakerOrb,
        facing: CombatFacing.right,
        clipCanvasSize: const Size(244, 262),
        clipBaseline: 235 / 262,
        idleCanvasSize: const Size(196, 238),
        idleBaseline: 211 / 238,
      );

  static final CombatCharacterDefinition maleGuardian =
      CombatCharacterDefinition(
        id: CombatCharacterIds.maleGuardian,
        displayName: 'Guardian',
        attack: _move(
          'male_guardian_attack',
          CombatMoveType.weaponSlash,
          238 / 263,
        ),
        hurt: _move(
          'male_guardian_hurt',
          CombatMoveType.weaponSlash,
          235 / 263,
        ),
        idleAsset: AssetPaths.heroBoyLv5,
        archetype: CombatArchetypes.guardianSpear,
        facing: CombatFacing.right,
        clipCanvasSize: const Size(245, 263),
        clipBaseline: 238 / 263,
        idleCanvasSize: const Size(197, 239),
        idleBaseline: 211 / 239,
      );

  static final CombatCharacterDefinition femaleGuardian =
      CombatCharacterDefinition(
        id: CombatCharacterIds.femaleGuardian,
        displayName: 'Guardian',
        attack: _move(
          'female_guardian_attack',
          CombatMoveType.weaponSlash,
          238 / 263,
        ),
        hurt: _move(
          'female_guardian_hurt',
          CombatMoveType.weaponSlash,
          235 / 263,
        ),
        idleAsset: AssetPaths.heroGirlLv5,
        archetype: CombatArchetypes.guardianSpear,
        facing: CombatFacing.right,
        clipCanvasSize: const Size(245, 263),
        clipBaseline: 238 / 263,
        idleCanvasSize: const Size(197, 239),
        idleBaseline: 211 / 239,
      );

  static final CombatCharacterDefinition maleSage = CombatCharacterDefinition(
    id: CombatCharacterIds.maleSage,
    displayName: 'Sage',
    attack: _move('male_sage_attack', CombatMoveType.magicBeam, 235 / 262),
    hurt: _move('male_sage_hurt', CombatMoveType.magicBeam, 235 / 262),
    idleAsset: AssetPaths.heroBoyLv10,
    archetype: CombatArchetypes.sageBeam,
    facing: CombatFacing.right,
    clipCanvasSize: const Size(245, 262),
    clipBaseline: 235 / 262,
    idleCanvasSize: const Size(197, 238),
    idleBaseline: 211 / 238,
  );

  static final CombatCharacterDefinition femaleSage = CombatCharacterDefinition(
    id: CombatCharacterIds.femaleSage,
    displayName: 'Sage',
    attack: _move('female_sage_attack', CombatMoveType.magicBeam, 235 / 262),
    hurt: _move('female_sage_hurt', CombatMoveType.magicBeam, 235 / 262),
    idleAsset: AssetPaths.heroGirlLv10,
    archetype: CombatArchetypes.sageBeam,
    facing: CombatFacing.right,
    clipCanvasSize: const Size(245, 262),
    clipBaseline: 235 / 262,
    idleCanvasSize: const Size(197, 238),
    idleBaseline: 211 / 238,
  );

  // ─── Enemies ─────────────────────────────────────────────────────────────

  static final CombatCharacterDefinition greenSlime = CombatCharacterDefinition(
    id: CombatCharacterIds.greenSlime,
    displayName: 'Green Slime',
    attack: _move('slime_attack', CombatMoveType.jump, 165 / 180),
    hurt: _move('slime_hurt', CombatMoveType.jump, 165 / 180),
    idleAsset: AssetPaths.greenSlime,
    archetype: CombatArchetypes.slimeSlam,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(180, 180),
    clipBaseline: 165 / 180,
    idleCanvasSize: const Size(144, 144),
    idleBaseline: 133 / 144,
  );

  static final CombatCharacterDefinition redMushroom =
      CombatCharacterDefinition(
        id: CombatCharacterIds.redMushroom,
        displayName: 'Red Mushroom',
        attack: _move(
          'red_mushroom_attack',
          CombatMoveType.projectile,
          169 / 169,
        ),
        hurt: _move('red_mushroom_hurt', CombatMoveType.projectile, 169 / 169),
        idleAsset: AssetPaths.redMushroom,
        archetype: CombatArchetypes.mushroomSpore,
        facing: CombatFacing.left,
        clipCanvasSize: const Size(193, 169),
        clipBaseline: 1,
        idleCanvasSize: const Size(145, 145),
        idleBaseline: 1,
      );

  static final CombatCharacterDefinition hungryRat = CombatCharacterDefinition(
    id: CombatCharacterIds.hungryRat,
    displayName: 'Hungry Rat',
    attack: _move('hungry_rat_attack', CombatMoveType.melee, 169 / 169),
    hurt: _move('hungry_rat_hurt', CombatMoveType.melee, 169 / 169),
    idleAsset: AssetPaths.hungryRat,
    archetype: CombatArchetypes.ratBite,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(192, 169),
    clipBaseline: 1,
    idleCanvasSize: const Size(144, 145),
    idleBaseline: 1,
  );

  static final CombatCharacterDefinition grumpyGoblin =
      CombatCharacterDefinition(
        id: CombatCharacterIds.grumpyGoblin,
        displayName: 'Grumpy Goblin',
        attack: _move('grumpy_goblin_attack', CombatMoveType.melee, 169 / 169),
        hurt: _move('grumpy_goblin_hurt', CombatMoveType.melee, 169 / 169),
        idleAsset: AssetPaths.grumpyGoblin,
        archetype: CombatArchetypes.goblinClub,
        facing: CombatFacing.left,
        clipCanvasSize: const Size(193, 169),
        clipBaseline: 1,
        idleCanvasSize: const Size(145, 145),
        idleBaseline: 1,
      );

  static final CombatCharacterDefinition boneSkeleton =
      CombatCharacterDefinition(
        id: CombatCharacterIds.boneSkeleton,
        displayName: 'Bone Skeleton',
        attack: _move(
          'bone_skeleton_attack',
          CombatMoveType.weaponSlash,
          169 / 169,
        ),
        hurt: _move(
          'bone_skeleton_hurt',
          CombatMoveType.weaponSlash,
          169 / 169,
        ),
        idleAsset: AssetPaths.boneSkeleton,
        archetype: CombatArchetypes.skeletonSlash,
        facing: CombatFacing.left,
        clipCanvasSize: const Size(192, 169),
        clipBaseline: 1,
        idleCanvasSize: const Size(144, 145),
        idleBaseline: 1,
      );

  static final CombatCharacterDefinition greedyGhost =
      CombatCharacterDefinition(
        id: CombatCharacterIds.greedyGhost,
        displayName: 'Greedy Ghost',
        attack: _move(
          'greedy_ghost_attack',
          CombatMoveType.projectile,
          163 / 168,
        ),
        hurt: _move('greedy_ghost_hurt', CombatMoveType.projectile, 163 / 168),
        idleAsset: AssetPaths.greedyGhost,
        archetype: CombatArchetypes.ghostSpectral,
        facing: CombatFacing.left,
        clipCanvasSize: const Size(193, 168),
        clipBaseline: 163 / 168,
        idleCanvasSize: const Size(145, 144),
        idleBaseline: 139 / 144,
      );

  static final CombatCharacterDefinition nightBat = CombatCharacterDefinition(
    id: CombatCharacterIds.nightBat,
    displayName: 'Night Bat',
    attack: _move('night_bat_attack', CombatMoveType.flying, 145 / 168),
    hurt: _move('night_bat_hurt', CombatMoveType.flying, 139 / 168),
    idleAsset: AssetPaths.nightBat,
    archetype: CombatArchetypes.batSwoop,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(193, 168),
    clipBaseline: 145 / 168,
    idleCanvasSize: const Size(145, 144),
    idleBaseline: 115 / 144,
  );

  static final CombatCharacterDefinition littleImp = CombatCharacterDefinition(
    id: CombatCharacterIds.littleImp,
    displayName: 'Little Imp',
    attack: _move('little_imp_attack', CombatMoveType.projectile, 157 / 169),
    hurt: _move('little_imp_hurt', CombatMoveType.projectile, 157 / 169),
    idleAsset: AssetPaths.littleImp,
    archetype: CombatArchetypes.impFireball,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(193, 169),
    clipBaseline: 157 / 169,
    idleCanvasSize: const Size(145, 145),
    idleBaseline: 133 / 145,
  );

  static final CombatCharacterDefinition webSpider = CombatCharacterDefinition(
    id: CombatCharacterIds.webSpider,
    displayName: 'Web Spider',
    attack: _move('web_spider_attack', CombatMoveType.projectile, 163 / 169),
    hurt: _move('web_spider_hurt', CombatMoveType.projectile, 163 / 169),
    idleAsset: AssetPaths.webSpider,
    archetype: CombatArchetypes.spiderWeb,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(193, 169),
    clipBaseline: 163 / 169,
    idleCanvasSize: const Size(145, 145),
    idleBaseline: 139 / 145,
  );

  static final CombatCharacterDefinition sandScorpion =
      CombatCharacterDefinition(
        id: CombatCharacterIds.sandScorpion,
        displayName: 'Sand Scorpion',
        attack: _move('sand_scorpion_attack', CombatMoveType.melee, 163 / 168),
        hurt: _move('sand_scorpion_hurt', CombatMoveType.melee, 163 / 168),
        idleAsset: AssetPaths.sandScorpion,
        archetype: CombatArchetypes.scorpionTail,
        facing: CombatFacing.left,
        clipCanvasSize: const Size(193, 168),
        clipBaseline: 163 / 168,
        idleCanvasSize: const Size(145, 144),
        idleBaseline: 139 / 144,
      );

  static final CombatCharacterDefinition medusa = CombatCharacterDefinition(
    id: CombatCharacterIds.medusa,
    displayName: 'Medusa',
    attack: _move('medusa_attack', CombatMoveType.projectile, 205 / 205),
    hurt: _move('medusa_hurt', CombatMoveType.projectile, 205 / 205),
    idleAsset: AssetPaths.medusa,
    archetype: CombatArchetypes.medusaBolt,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(210, 205),
    clipBaseline: 1,
    idleCanvasSize: const Size(162, 181),
    idleBaseline: 1,
  );

  static final CombatCharacterDefinition minotaur = CombatCharacterDefinition(
    id: CombatCharacterIds.minotaur,
    displayName: 'Minotaur',
    attack: _move('minotaur_attack', CombatMoveType.weaponSlash, 204 / 205),
    hurt: _move('minotaur_hurt', CombatMoveType.weaponSlash, 201 / 205),
    idleAsset: AssetPaths.minotaur,
    archetype: CombatArchetypes.minotaurAxe,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(211, 205),
    clipBaseline: 204 / 205,
    idleCanvasSize: const Size(163, 181),
    idleBaseline: 177 / 181,
  );

  static final CombatCharacterDefinition cyclops = CombatCharacterDefinition(
    id: CombatCharacterIds.cyclops,
    displayName: 'Cyclops',
    attack: _move('cyclops_attack', CombatMoveType.heavy, 204 / 205),
    hurt: _move('cyclops_hurt', CombatMoveType.heavy, 201 / 205),
    idleAsset: AssetPaths.cyclops,
    archetype: CombatArchetypes.cyclopsSlam,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(211, 205),
    clipBaseline: 204 / 205,
    idleCanvasSize: const Size(163, 181),
    idleBaseline: 177 / 181,
  );

  static final CombatCharacterDefinition hydra = CombatCharacterDefinition(
    id: CombatCharacterIds.hydra,
    displayName: 'Hydra',
    attack: _move('hydra_attack', CombatMoveType.melee, 205 / 205),
    hurt: _move('hydra_hurt', CombatMoveType.melee, 205 / 205),
    idleAsset: AssetPaths.hydra,
    archetype: CombatArchetypes.hydraLunge,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(210, 205),
    clipBaseline: 1,
    idleCanvasSize: const Size(162, 181),
    idleBaseline: 1,
  );

  static final CombatCharacterDefinition fogTitan = CombatCharacterDefinition(
    id: CombatCharacterIds.fogTitan,
    displayName: 'Fog Titan',
    attack: _move('fog_titan_attack', CombatMoveType.heavy, 205 / 205),
    hurt: _move('fog_titan_hurt', CombatMoveType.heavy, 205 / 205),
    idleAsset: AssetPaths.fogTitan,
    archetype: CombatArchetypes.titanStaff,
    facing: CombatFacing.left,
    clipCanvasSize: const Size(211, 205),
    clipBaseline: 1,
    idleCanvasSize: const Size(163, 181),
    idleBaseline: 1,
  );

  /// Every hero variant by id.
  static final List<CombatCharacterDefinition> heroes =
      <CombatCharacterDefinition>[
        maleTraveler,
        femaleTraveler,
        maleSpeaker,
        femaleSpeaker,
        maleGuardian,
        femaleGuardian,
        maleSage,
        femaleSage,
      ];

  /// Every enemy by id.
  static final List<CombatCharacterDefinition> enemies =
      <CombatCharacterDefinition>[
        greenSlime,
        redMushroom,
        hungryRat,
        grumpyGoblin,
        boneSkeleton,
        greedyGhost,
        nightBat,
        littleImp,
        webSpider,
        sandScorpion,
        medusa,
        minotaur,
        cyclops,
        hydra,
        fogTitan,
      ];

  /// Every character by id.
  static final Map<String, CombatCharacterDefinition> byId =
      <String, CombatCharacterDefinition>{
        for (final character in <CombatCharacterDefinition>[
          ...heroes,
          ...enemies,
        ])
          character.id: character,
      };

  /// The effect used for every impact, unless a character adds its own.
  static CombatEffectDefinition get impactEffect => CombatEffects.impactBurst;

  /// Resolves the hero variant for the current player identity.
  ///
  /// The class name comes from the backend hero class curve; the level is
  /// only used as a fallback when the class is unknown.
  static CombatCharacterDefinition heroFor({
    required int heroIndex,
    required String? heroClassName,
    required int heroLevel,
  }) {
    final isGirl = heroIndex == 1;
    switch (_normalizeHeroClass(heroClassName)) {
      case 'Speaker':
        return isGirl ? femaleSpeaker : maleSpeaker;
      case 'Guardian':
        return isGirl ? femaleGuardian : maleGuardian;
      case 'Sage':
        return isGirl ? femaleSage : maleSage;
      case 'Traveler':
      default:
        if (_normalizeHeroClass(heroClassName) != null) {
          return isGirl ? femaleTraveler : maleTraveler;
        }
        // No class information: fall back to the evolution curve.
        if (heroLevel >= 10) return isGirl ? femaleSage : maleSage;
        if (heroLevel >= 5) return isGirl ? femaleGuardian : maleGuardian;
        if (heroLevel >= 3) return isGirl ? femaleSpeaker : maleSpeaker;
        return isGirl ? femaleTraveler : maleTraveler;
    }
  }

  /// Resolves the enemy definition for a lesson enemy.
  static CombatCharacterDefinition? enemyFor(LessonEnemy? enemy) {
    if (enemy == null) return null;
    return byId[enemy.id];
  }

  /// Normalizes the backend hero class name to a registry key.
  static String? _normalizeHeroClass(String? heroClassName) {
    if (heroClassName == null) return null;
    final normalized = heroClassName.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (normalized.startsWith('traveler')) return 'Traveler';
    if (normalized.startsWith('speaker')) return 'Speaker';
    if (normalized.startsWith('guardian')) return 'Guardian';
    if (normalized.startsWith('sage') || normalized.startsWith('master')) {
      return 'Sage';
    }
    return null;
  }
}
