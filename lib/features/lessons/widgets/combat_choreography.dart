import 'package:glossa_app/core/constants/assets.dart';

/// The reusable combat vocabulary used by the choreography layer.
///
/// The sprite-sheet player does not know how a move is choreographed. These
/// types let ranged, slashing, flying, magical and heavy attacks reuse the
/// same frame player and impact callback without changing its runtime.
enum CombatMoveType {
  /// Close-range strike that closes the gap to the defender.
  melee,

  /// A hop/slam whose vertical motion is part of the move itself.
  jump,

  /// A swung weapon that needs a slash arc at the contact point.
  weaponSlash,

  /// A flying swoop that travels through the air.
  flying,

  /// A projectile that is released and then travels to the defender.
  projectile,

  /// A sustained magical beam.
  magicBeam,

  /// A heavy ground impact with a shockwave.
  heavy,
}

/// Which easing curve drives the approach phase of a closing attack.
enum CombatApproachCurve {
  /// The attacker accelerates into the strike (slashing, lunging moves).
  accelerate,

  /// The attacker decelerates into the strike (heavy body moves).
  decelerate,
}

/// A character animation paired with the metadata that describes its frames.
class CombatMoveDefinition {
  const CombatMoveDefinition({
    required this.id,
    required this.spriteAsset,
    required this.metadataAsset,
    required this.type,
    required this.groundBaseline,
  });

  /// Stable clip id, e.g. `bone_skeleton_attack`.
  final String id;

  /// Asset path of the packed sprite sheet.
  final String spriteAsset;

  /// Asset path of the JSON metadata describing the frames.
  final String metadataAsset;

  /// The choreography family this move belongs to.
  final CombatMoveType type;

  /// Fraction of the clip canvas height where the ground line sits.
  ///
  /// The value is measured from the opaque pixels of the supplied artwork,
  /// so every clip stands exactly on the battlefield floor. Attack and hurt
  /// clips can differ (a lunge reaches lower than the idle pose), which is
  /// why the ground line belongs to the clip and not only to the character.
  final double groundBaseline;
}

/// Describes who attacks, who reacts and how those clips are paired.
class CombatChoreography {
  const CombatChoreography({
    required this.id,
    required this.attackerMove,
    required this.defenderMove,
    required this.type,
  });

  final String id;
  final CombatMoveDefinition attackerMove;
  final CombatMoveDefinition defenderMove;
  final CombatMoveType type;
}

/// The reusable archetypes that describe *how* a character attacks.
///
/// Every number in here is relative (a fraction of the real gap between the
/// two characters or a fraction of the clip timeline) so the choreography
/// adapts to the real battlefield geometry and to the real frame durations
/// read from the clip metadata.
class CombatArchetypeDefinition {
  const CombatArchetypeDefinition({
    required this.id,
    required this.moveType,
    required this.closesDistance,
    required this.approachFraction,
    required this.anticipationRatio,
    required this.holdFraction,
    required this.anticipationLean,
    required this.approachCurve,
    required this.verticalLiftFraction,
    required this.shadowLiftFraction,
    required this.projectileEffectId,
    required this.impactEffectId,
    required this.approachEffectId,
    required this.landingEffectId,
  });

  /// Stable archetype id.
  final String id;

  /// The choreography family of the move.
  final CombatMoveType moveType;

  /// Whether the attacker physically closes the gap to the defender.
  final bool closesDistance;

  /// Fraction of the battlefield gap the attacker closes while approaching.
  final double approachFraction;

  /// Fraction of the impact time at which the approach starts.
  final double anticipationRatio;

  /// Fraction of the total clip duration spent holding the contact pose.
  final double holdFraction;

  /// Backward lean (in logical pixels) before the approach starts.
  final double anticipationLean;

  /// Easing used for the approach phase.
  final CombatApproachCurve approachCurve;

  /// Extra vertical translation applied to the sprite.
  ///
  /// Expressed as a fraction of the character stage height. `0` means the
  /// supplied frames already encode the vertical motion.
  final double verticalLiftFraction;

  /// How high the ground shadow rises while the attacker is airborne.
  ///
  /// Expressed as a fraction of the character stage height. This is used for
  /// moves whose vertical motion is baked into the supplied frames (the
  /// Green Slime hop), so the shadow reacts even though the sprite does not
  /// move vertically.
  final double shadowLiftFraction;

  /// Effect clip that travels from the attacker to the defender.
  final String? projectileEffectId;

  /// Extra effect shown at the contact point.
  final String? impactEffectId;

  /// Effect shown while the attacker closes the gap.
  final String? approachEffectId;

  /// Effect shown when the attacker lands after a jump.
  final String? landingEffectId;

  /// Whether this archetype releases a travelling projectile.
  bool get isRanged => projectileEffectId != null;
}

/// The catalog of reusable attack archetypes.
abstract final class CombatArchetypes {
  static const CombatArchetypeDefinition travelerDash =
      CombatArchetypeDefinition(
        id: 'traveler_dash',
        moveType: CombatMoveType.melee,
        closesDistance: true,
        approachFraction: 0.53,
        anticipationRatio: 0.528,
        holdFraction: 0.078,
        anticipationLean: 4,
        approachCurve: CombatApproachCurve.accelerate,
        verticalLiftFraction: 0,
        shadowLiftFraction: 0,
        projectileEffectId: null,
        impactEffectId: null,
        approachEffectId: 'dash_dust',
        landingEffectId: null,
      );

  static const CombatArchetypeDefinition speakerOrb = CombatArchetypeDefinition(
    id: 'speaker_orb',
    moveType: CombatMoveType.projectile,
    closesDistance: false,
    approachFraction: 0,
    anticipationRatio: 0,
    holdFraction: 0.08,
    anticipationLean: 0,
    approachCurve: CombatApproachCurve.decelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0,
    projectileEffectId: 'magic_orb',
    impactEffectId: null,
    approachEffectId: null,
    landingEffectId: null,
  );

  static const CombatArchetypeDefinition guardianSpear =
      CombatArchetypeDefinition(
        id: 'guardian_spear',
        moveType: CombatMoveType.weaponSlash,
        closesDistance: true,
        approachFraction: 0.45,
        anticipationRatio: 0.5,
        holdFraction: 0.09,
        anticipationLean: 3,
        approachCurve: CombatApproachCurve.accelerate,
        verticalLiftFraction: 0,
        shadowLiftFraction: 0,
        projectileEffectId: null,
        impactEffectId: 'weapon_slash',
        approachEffectId: 'dash_dust',
        landingEffectId: null,
      );

  static const CombatArchetypeDefinition sageBeam = CombatArchetypeDefinition(
    id: 'sage_beam',
    moveType: CombatMoveType.magicBeam,
    closesDistance: false,
    approachFraction: 0,
    anticipationRatio: 0,
    holdFraction: 0.08,
    anticipationLean: 0,
    approachCurve: CombatApproachCurve.decelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0,
    projectileEffectId: 'magic_beam',
    impactEffectId: null,
    approachEffectId: null,
    landingEffectId: null,
  );

  static const CombatArchetypeDefinition slimeSlam = CombatArchetypeDefinition(
    id: 'slime_slam',
    moveType: CombatMoveType.jump,
    closesDistance: true,
    approachFraction: 0.55,
    anticipationRatio: 0.457,
    holdFraction: 0.091,
    anticipationLean: 3,
    approachCurve: CombatApproachCurve.decelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0.21,
    projectileEffectId: null,
    impactEffectId: null,
    approachEffectId: null,
    landingEffectId: 'landing_dust',
  );

  static const CombatArchetypeDefinition mushroomSpore =
      CombatArchetypeDefinition(
        id: 'mushroom_spore',
        moveType: CombatMoveType.projectile,
        closesDistance: false,
        approachFraction: 0,
        anticipationRatio: 0,
        holdFraction: 0.08,
        anticipationLean: 0,
        approachCurve: CombatApproachCurve.decelerate,
        verticalLiftFraction: -0.06,
        shadowLiftFraction: 0,
        projectileEffectId: 'spore_cloud',
        impactEffectId: null,
        approachEffectId: null,
        landingEffectId: null,
      );

  static const CombatArchetypeDefinition ratBite = CombatArchetypeDefinition(
    id: 'rat_bite',
    moveType: CombatMoveType.melee,
    closesDistance: true,
    approachFraction: 0.52,
    anticipationRatio: 0.42,
    holdFraction: 0.07,
    anticipationLean: 3,
    approachCurve: CombatApproachCurve.accelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0,
    projectileEffectId: null,
    impactEffectId: null,
    approachEffectId: 'dash_dust',
    landingEffectId: null,
  );

  static const CombatArchetypeDefinition goblinClub = CombatArchetypeDefinition(
    id: 'goblin_club',
    moveType: CombatMoveType.melee,
    closesDistance: true,
    approachFraction: 0.45,
    anticipationRatio: 0.5,
    holdFraction: 0.09,
    anticipationLean: 3,
    approachCurve: CombatApproachCurve.accelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0,
    projectileEffectId: null,
    impactEffectId: null,
    approachEffectId: 'dash_dust',
    landingEffectId: null,
  );

  static const CombatArchetypeDefinition skeletonSlash =
      CombatArchetypeDefinition(
        id: 'skeleton_slash',
        moveType: CombatMoveType.weaponSlash,
        closesDistance: true,
        approachFraction: 0.48,
        anticipationRatio: 0.48,
        holdFraction: 0.09,
        anticipationLean: 3,
        approachCurve: CombatApproachCurve.accelerate,
        verticalLiftFraction: 0,
        shadowLiftFraction: 0,
        projectileEffectId: null,
        impactEffectId: 'weapon_slash',
        approachEffectId: 'dash_dust',
        landingEffectId: null,
      );

  static const CombatArchetypeDefinition ghostSpectral =
      CombatArchetypeDefinition(
        id: 'ghost_spectral',
        moveType: CombatMoveType.projectile,
        closesDistance: false,
        approachFraction: 0,
        anticipationRatio: 0,
        holdFraction: 0.08,
        anticipationLean: 0,
        approachCurve: CombatApproachCurve.decelerate,
        verticalLiftFraction: -0.08,
        shadowLiftFraction: 0,
        projectileEffectId: 'spectral_energy',
        impactEffectId: null,
        approachEffectId: null,
        landingEffectId: null,
      );

  static const CombatArchetypeDefinition batSwoop = CombatArchetypeDefinition(
    id: 'bat_swoop',
    moveType: CombatMoveType.flying,
    closesDistance: true,
    approachFraction: 0.62,
    anticipationRatio: 0.4,
    holdFraction: 0.06,
    anticipationLean: 2,
    approachCurve: CombatApproachCurve.accelerate,
    verticalLiftFraction: -0.18,
    shadowLiftFraction: 0,
    projectileEffectId: null,
    impactEffectId: null,
    approachEffectId: 'dash_dust',
    landingEffectId: null,
  );

  static const CombatArchetypeDefinition impFireball =
      CombatArchetypeDefinition(
        id: 'imp_fireball',
        moveType: CombatMoveType.projectile,
        closesDistance: false,
        approachFraction: 0,
        anticipationRatio: 0,
        holdFraction: 0.08,
        anticipationLean: 0,
        approachCurve: CombatApproachCurve.decelerate,
        verticalLiftFraction: 0,
        shadowLiftFraction: 0,
        projectileEffectId: 'fireball',
        impactEffectId: null,
        approachEffectId: null,
        landingEffectId: null,
      );

  static const CombatArchetypeDefinition spiderWeb = CombatArchetypeDefinition(
    id: 'spider_web',
    moveType: CombatMoveType.projectile,
    closesDistance: false,
    approachFraction: 0,
    anticipationRatio: 0,
    holdFraction: 0.08,
    anticipationLean: 0,
    approachCurve: CombatApproachCurve.decelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0,
    projectileEffectId: 'web_projectile',
    impactEffectId: null,
    approachEffectId: null,
    landingEffectId: null,
  );

  static const CombatArchetypeDefinition scorpionTail =
      CombatArchetypeDefinition(
        id: 'scorpion_tail',
        moveType: CombatMoveType.melee,
        closesDistance: true,
        approachFraction: 0.44,
        anticipationRatio: 0.5,
        holdFraction: 0.09,
        anticipationLean: 3,
        approachCurve: CombatApproachCurve.accelerate,
        verticalLiftFraction: 0,
        shadowLiftFraction: 0,
        projectileEffectId: null,
        impactEffectId: null,
        approachEffectId: 'dash_dust',
        landingEffectId: null,
      );

  static const CombatArchetypeDefinition medusaBolt = CombatArchetypeDefinition(
    id: 'medusa_bolt',
    moveType: CombatMoveType.projectile,
    closesDistance: false,
    approachFraction: 0,
    anticipationRatio: 0,
    holdFraction: 0.08,
    anticipationLean: 0,
    approachCurve: CombatApproachCurve.decelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0,
    projectileEffectId: 'magic_orb',
    impactEffectId: null,
    approachEffectId: null,
    landingEffectId: null,
  );

  static const CombatArchetypeDefinition minotaurAxe =
      CombatArchetypeDefinition(
        id: 'minotaur_axe',
        moveType: CombatMoveType.weaponSlash,
        closesDistance: true,
        approachFraction: 0.45,
        anticipationRatio: 0.48,
        holdFraction: 0.09,
        anticipationLean: 4,
        approachCurve: CombatApproachCurve.accelerate,
        verticalLiftFraction: 0,
        shadowLiftFraction: 0,
        projectileEffectId: null,
        impactEffectId: 'weapon_slash',
        approachEffectId: 'dash_dust',
        landingEffectId: null,
      );

  static const CombatArchetypeDefinition cyclopsSlam =
      CombatArchetypeDefinition(
        id: 'cyclops_slam',
        moveType: CombatMoveType.heavy,
        closesDistance: true,
        approachFraction: 0.42,
        anticipationRatio: 0.52,
        holdFraction: 0.1,
        anticipationLean: 5,
        approachCurve: CombatApproachCurve.decelerate,
        verticalLiftFraction: 0,
        shadowLiftFraction: 0,
        projectileEffectId: null,
        impactEffectId: 'shockwave',
        approachEffectId: null,
        landingEffectId: 'landing_dust',
      );

  static const CombatArchetypeDefinition hydraLunge = CombatArchetypeDefinition(
    id: 'hydra_lunge',
    moveType: CombatMoveType.melee,
    closesDistance: true,
    approachFraction: 0.5,
    anticipationRatio: 0.46,
    holdFraction: 0.08,
    anticipationLean: 4,
    approachCurve: CombatApproachCurve.accelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0,
    projectileEffectId: null,
    impactEffectId: null,
    approachEffectId: 'dash_dust',
    landingEffectId: null,
  );

  static const CombatArchetypeDefinition titanStaff = CombatArchetypeDefinition(
    id: 'titan_staff',
    moveType: CombatMoveType.heavy,
    closesDistance: true,
    approachFraction: 0.4,
    anticipationRatio: 0.52,
    holdFraction: 0.1,
    anticipationLean: 5,
    approachCurve: CombatApproachCurve.decelerate,
    verticalLiftFraction: 0,
    shadowLiftFraction: 0,
    projectileEffectId: null,
    impactEffectId: 'shockwave',
    approachEffectId: null,
    landingEffectId: 'landing_dust',
  );

  /// Every archetype by id.
  static const Map<String, CombatArchetypeDefinition> byId =
      <String, CombatArchetypeDefinition>{
        'traveler_dash': travelerDash,
        'speaker_orb': speakerOrb,
        'guardian_spear': guardianSpear,
        'sage_beam': sageBeam,
        'slime_slam': slimeSlam,
        'mushroom_spore': mushroomSpore,
        'rat_bite': ratBite,
        'goblin_club': goblinClub,
        'skeleton_slash': skeletonSlash,
        'ghost_spectral': ghostSpectral,
        'bat_swoop': batSwoop,
        'imp_fireball': impFireball,
        'spider_web': spiderWeb,
        'scorpion_tail': scorpionTail,
        'medusa_bolt': medusaBolt,
        'minotaur_axe': minotaurAxe,
        'cyclops_slam': cyclopsSlam,
        'hydra_lunge': hydraLunge,
        'titan_staff': titanStaff,
      };
}

/// Backwards-compatible access to the approved Traveler/Green Slime clips.
///
/// The full library now lives in the combat animation registry; these
/// constants stay because the approved pair is the physical-test baseline.
abstract final class CombatChoreographies {
  static const CombatMoveDefinition travelerAttack = CombatMoveDefinition(
    id: 'traveler_attack',
    spriteAsset: AssetPaths.travelerAttackSheet,
    metadataAsset: AssetPaths.travelerAttackMetadata,
    type: CombatMoveType.melee,
    groundBaseline: 211 / 238,
  );

  static const CombatMoveDefinition travelerHurt = CombatMoveDefinition(
    id: 'traveler_hurt',
    spriteAsset: AssetPaths.travelerHurtSheet,
    metadataAsset: AssetPaths.travelerHurtMetadata,
    type: CombatMoveType.melee,
    groundBaseline: 211 / 238,
  );

  static const CombatMoveDefinition slimeAttack = CombatMoveDefinition(
    id: 'slime_attack',
    spriteAsset: AssetPaths.slimeAttackSheet,
    metadataAsset: AssetPaths.slimeAttackMetadata,
    type: CombatMoveType.jump,
    groundBaseline: 165 / 180,
  );

  static const CombatMoveDefinition slimeHurt = CombatMoveDefinition(
    id: 'slime_hurt',
    spriteAsset: AssetPaths.slimeHurtSheet,
    metadataAsset: AssetPaths.slimeHurtMetadata,
    type: CombatMoveType.jump,
    groundBaseline: 165 / 180,
  );

  static const CombatChoreography travelerAttacksSlime = CombatChoreography(
    id: 'traveler_attacks_slime',
    attackerMove: travelerAttack,
    defenderMove: slimeHurt,
    type: CombatMoveType.melee,
  );

  static const CombatChoreography slimeAttacksTraveler = CombatChoreography(
    id: 'slime_attacks_traveler',
    attackerMove: slimeAttack,
    defenderMove: travelerHurt,
    type: CombatMoveType.jump,
  );
}
