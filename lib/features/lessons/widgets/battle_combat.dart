import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/animation/sprite_sheet_player.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/core/widgets/progress_bar.dart';
import 'package:glossa_app/features/lessons/widgets/battle_effects.dart';
import 'package:glossa_app/features/lessons/widgets/combat_animation_registry.dart';
import 'package:glossa_app/features/lessons/widgets/combat_choreography.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';
import 'package:glossa_app/features/lessons/widgets/victory_asset_registry.dart';

/// Backwards-compatible resolver for the production victory registry.
///
/// Prefer [HeroVictoryAssetRegistry.resolve], which also exposes the static
/// fallback flag for a composition that currently has no visible frames.
@Deprecated('Use HeroVictoryAssetRegistry.resolve for Stage 4 celebrations.')
String heroVictoryAsset({
  required String? heroClassName,
  required int heroIndex,
}) =>
    HeroVictoryAssetRegistry.resolve(
      heroClassName: heroClassName,
      heroIndex: heroIndex,
    ).assetPath;

double _phase(double t, double start, double end) {
  if (end <= start) return t >= end ? 1 : 0;
  return ((t - start) / (end - start)).clamp(0.0, 1.0);
}

double _lerp(double start, double end, double progress) =>
    start + (end - start) * progress;

class _CombatFrame {
  const _CombatFrame({this.dx = 0, this.dy = 0, this.flash = 0});

  final double dx;
  final double dy;
  final double flash;

  static const idle = _CombatFrame();
}

enum _ClipRole { attack, hurt }

/// The two frame-based phases of a sheet-driven combat round.
enum _SheetPhase { attack, defender }

/// A combat effect that is currently playing on the battlefield.
class _EffectInstance {
  const _EffectInstance({
    required this.id,
    required this.asset,
    required this.position,
    required this.size,
    required this.flipX,
    this.endPosition,
  });

  final String id;
  final SpriteSheetAsset asset;
  final Offset position;
  final Offset? endPosition;
  final Size size;
  final bool flipX;

  /// Whether the effect travels from [position] to [endPosition].
  bool get travelling => endPosition != null;
}

/// Responsive RPG battlefield driven by the centralized combat animation
/// registry.
///
/// Every hero variant, every enemy and every supplied effect clip is
/// resolved through [CombatAnimationRegistry]; the engine itself contains no
/// per-character special cases.
class LessonBattleArena extends StatefulWidget {
  const LessonBattleArena({
    super.key,
    this.height = 240,
    required this.heroIndex,
    required this.heroLevel,
    this.heroClassName,
    required this.enemy,
    required this.totalExercises,
    required this.correctAnswers,
    this.enemyHpMax,
    this.enemyHpRemaining,
    this.statusLabel,
    this.reviewingMistakes = false,
    this.showBackdrop = true,
    this.showStatusRow = true,
    this.groundLineFactor,
  });

  final double height;
  final int heroIndex;
  final int heroLevel;
  final String? heroClassName;
  final LessonEnemy? enemy;
  final int totalExercises;
  final int correctAnswers;
  /// Authoritative enemy HP values (strict battle health). When provided,
  /// these are used instead of correctAnswers/totalExercises.
  final int? enemyHpMax;
  final int? enemyHpRemaining;
  final String? statusLabel;
  final bool reviewingMistakes;

  /// Whether the arena paints its own pixel backdrop and ground platform.
  ///
  /// The lesson HUD owns the rounded battlefield container (sky, clouds and
  /// yellow ground), so the hosted arena leaves the backdrop transparent and
  /// only renders the characters, their shadows and the combat effects.
  final bool showBackdrop;

  /// Whether the arena renders the classic name/status row above the stage.
  ///
  /// When the arena is hosted inside the lesson HUD the name pills are drawn
  /// by the HUD itself, so the arena only contributes the compact enemy HP
  /// chip that stays in sync with the impact frame.
  final bool showStatusRow;

  /// Distance of the ground line from the bottom of the stage, as a fraction
  /// of the stage height.
  ///
  /// `null` keeps the standalone layout (a fixed 38 px ground platform). The
  /// hosted arena uses the HUD ground band so both characters stand on the
  /// same floor as the static artwork.
  final double? groundLineFactor;

  /// Test hook that forces the static artwork fallback.
  ///
  /// The battle normally plays the supplied sprite sheets and only falls
  /// back to the original artwork when a sheet cannot be loaded. Tests use
  /// this switch to verify that fallback without evicting the shared asset
  /// cache, which would leave unfinished decodes behind.
  static bool debugForceStaticFallback = false;

  @override
  State<LessonBattleArena> createState() => LessonBattleArenaState();
}

class LessonBattleArenaState extends State<LessonBattleArena>
    with TickerProviderStateMixin {
  late final AnimationController _entrance;
  late final AnimationController _fallbackHero;
  late final AnimationController _fallbackEnemy;
  late final AnimationController _reaction;
  late final AnimationController _enemyDefeat;
  late final AnimationController _heroDefeat;
  late final SpriteSheetPlayerController _attackerSheetController;
  late final SpriteSheetPlayerController _defenderSheetController;

  late bool _reduceMotion;
  late int _displayedEnemyHpRemaining;
  late int _validatedEnemyHpRemaining;
  late int _enemyHpMaxValue;

  bool _sequenceRunning = false;
  bool _sequenceStarted = false;
  bool _sheetImpactTriggered = false;
  bool _fallbackImpactTriggered = false;
  bool _attackerIsHero = true;
  bool _pendingDamage = false;
  bool _projectileReleased = false;
  bool _approachEffectSpawned = false;
  int _pendingValidatedEnemyHpRemaining = 0;
  bool _lastImpactWasHeroAttack = false;
  int _sequenceGeneration = 0;

  /// The resolved hero character (never null: the registry always resolves
  /// one of the eight variants).
  late CombatCharacterDefinition _heroCharacter;

  /// The resolved enemy character, when the lesson has one.
  CombatCharacterDefinition? _enemyCharacter;

  SpriteSheetAsset? _heroAttackClip;
  SpriteSheetAsset? _heroHurtClip;
  SpriteSheetAsset? _enemyAttackClip;
  SpriteSheetAsset? _enemyHurtClip;
  final Map<String, SpriteSheetAsset> _effectAssets =
      <String, SpriteSheetAsset>{};
  Future<void>? _preloadFuture;

  SpriteSheetAsset? _heroClip;
  SpriteSheetAsset? _enemyClip;
  CombatMoveDefinition? _heroMove;
  CombatMoveDefinition? _enemyMove;
  _ClipRole _heroClipRole = _ClipRole.attack;
  _ClipRole _enemyClipRole = _ClipRole.attack;
  int _heroClipSignal = 0;
  int _enemyClipSignal = 0;
  Completer<void>? _sheetAttackerDone;
  Completer<void>? _sheetDefenderDone;
  Completer<void>? _sheetImpactDone;

  CombatArchetypeDefinition? _activeArchetype;
  final List<_EffectInstance> _effects = <_EffectInstance>[];
  _BattleMetrics _lastMetrics = const _BattleMetrics(
    battleHeight: 200,
    groundHeight: 38,
    groundY: 162,
    heroWidth: 115,
    heroHeight: 140,
    heroBaseline: 0.886,
    enemyWidth: 103,
    enemyHeight: 103,
    enemyBaseline: 0.916,
    heroCenterX: 80,
    enemyCenterX: 240,
    heroApproachDistance: 0,
    enemyApproachDistance: 0,
    heroShadowWidth: 71,
    enemyShadowWidth: 70,
  );

  /// Test/inspection hooks (also handy for manual verification).
  String? debugLastAction;
  int debugHeroAttackCount = 0;
  int debugEnemyAttackCount = 0;
  int debugImpactCount = 0;
  int debugDisplayedCorrectAnswers = 0; // legacy name kept for tests
  String debugSequence = 'none';
  Offset? debugContactPoint;

  /// The archetype of the hero that is currently attacking.
  String get debugHeroStyle => _heroCharacter.archetype.id;

  /// The archetype of the enemy that is currently attacking.
  String get debugEnemyStyle => _enemyCharacter?.archetype.id ?? 'none';

  /// Whether the hero is using a real sprite-sheet animation.
  bool get debugUsesSpriteSheets => _heroClip != null || _enemyClip != null;

  /// Whether a travelling projectile was released this round.
  bool get debugProjectileReleased => _projectileReleased;

  /// Number of combat effects currently playing.
  int get debugActiveEffectCount => _effects.length;

  /// Sheet-time elapsed on the attacking clip (useful for manual checks).
  Duration get debugAttackerElapsed => _attackerSheetController.elapsed;

  /// Sheet-time elapsed on the reacting clip (useful for manual checks).
  Duration get debugDefenderElapsed => _defenderSheetController.elapsed;

  double get _playbackSpeed => _reduceMotion ? 2.4 : 1;

  bool get isAnimating =>
      _sequenceRunning ||
      _entrance.isAnimating ||
      _fallbackHero.isAnimating ||
      _fallbackEnemy.isAnimating ||
      _reaction.isAnimating ||
      _enemyDefeat.isAnimating ||
      _heroDefeat.isAnimating;

  int get _resolvedEnemyHpMax {
    final explicit = widget.enemyHpMax;
    if (explicit != null && explicit > 0) return explicit;
    final total = widget.totalExercises;
    return total <= 0 ? 1 : total;
  }

  int get _resolvedEnemyHpRemaining {
    final explicit = widget.enemyHpRemaining;
    if (explicit != null) return explicit.clamp(0, _resolvedEnemyHpMax);
    final maxHp = _resolvedEnemyHpMax;
    return (maxHp - widget.correctAnswers).clamp(0, maxHp);
  }

  double get debugEnemyHealth {
    final maxHp = _enemyHpMaxValue <= 0 ? 1 : _enemyHpMaxValue;
    return _displayedEnemyHpRemaining.clamp(0, maxHp) / maxHp;
  }

  @override
  void initState() {
    super.initState();
    _reduceMotion = false;
    _enemyHpMaxValue = _resolvedEnemyHpMax;
    _displayedEnemyHpRemaining = _resolvedEnemyHpRemaining;
    _validatedEnemyHpRemaining = _resolvedEnemyHpRemaining;
    debugDisplayedCorrectAnswers = (_enemyHpMaxValue - _displayedEnemyHpRemaining).clamp(0, _enemyHpMaxValue);

    _heroCharacter = _resolveHero();
    _enemyCharacter = CombatAnimationRegistry.enemyFor(widget.enemy);

    _entrance = AnimationController(vsync: this);
    _fallbackHero = AnimationController(vsync: this);
    _fallbackEnemy = AnimationController(vsync: this);
    _reaction = AnimationController(vsync: this);
    _enemyDefeat = AnimationController(vsync: this);
    _heroDefeat = AnimationController(vsync: this);
    _attackerSheetController = SpriteSheetPlayerController();
    _defenderSheetController = SpriteSheetPlayerController();
    _configureDurations();

    _fallbackHero.addListener(_handleFallbackHeroTick);
    _fallbackEnemy.addListener(_handleFallbackEnemyTick);
    _entrance.forward();
    _preloadFuture = _preloadCombatAssets();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = GlossaMotion.shouldReduceMotion(context);
    if (reduce != _reduceMotion) {
      _reduceMotion = reduce;
      _configureDurations();
    }
  }

  @override
  void didUpdateWidget(covariant LessonBattleArena oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newMax = _resolvedEnemyHpMax;
    final newRemaining = _resolvedEnemyHpRemaining;
    _enemyHpMaxValue = newMax;
    _validatedEnemyHpRemaining = newRemaining;
    final enemyChanged = oldWidget.enemy?.id != widget.enemy?.id;
    final maxChanged = oldWidget.enemyHpMax != widget.enemyHpMax ||
        oldWidget.totalExercises != widget.totalExercises;
    if (enemyChanged || maxChanged) {
      _displayedEnemyHpRemaining = newRemaining;
      debugDisplayedCorrectAnswers = (_enemyHpMaxValue - _displayedEnemyHpRemaining).clamp(0, _enemyHpMaxValue);
    } else if (newRemaining > _displayedEnemyHpRemaining && !_sequenceRunning) {
      // New run/reset: HP restored.
      _displayedEnemyHpRemaining = newRemaining;
      debugDisplayedCorrectAnswers = (_enemyHpMaxValue - _displayedEnemyHpRemaining).clamp(0, _enemyHpMaxValue);
    } else if (newRemaining < _displayedEnemyHpRemaining && !_sequenceRunning) {
      // Reliable fallback: authoritative HP dropped but no impact callback applied it.
      _displayedEnemyHpRemaining = newRemaining;
      debugDisplayedCorrectAnswers = (_enemyHpMaxValue - _displayedEnemyHpRemaining).clamp(0, _enemyHpMaxValue);
    }
    final pairChanged =
        oldWidget.heroIndex != widget.heroIndex ||
        oldWidget.heroClassName != widget.heroClassName ||
        oldWidget.heroLevel != widget.heroLevel ||
        oldWidget.enemy?.id != widget.enemy?.id;
    if (pairChanged) {
      _heroCharacter = _resolveHero();
      _enemyCharacter = CombatAnimationRegistry.enemyFor(widget.enemy);
      if (!_sequenceRunning) {
        _preloadFuture = _preloadCombatAssets();
      }
    }
  }

  CombatCharacterDefinition _resolveHero() => CombatAnimationRegistry.heroFor(
    heroIndex: widget.heroIndex,
    heroClassName: widget.heroClassName,
    heroLevel: widget.heroLevel,
  );

  void _configureDurations() {
    _entrance.duration = Duration(milliseconds: _reduceMotion ? 150 : 500);
    _fallbackHero.duration = Duration(milliseconds: _reduceMotion ? 320 : 700);
    _fallbackEnemy.duration = Duration(milliseconds: _reduceMotion ? 320 : 700);
    _reaction.duration = Duration(milliseconds: _reduceMotion ? 120 : 280);
    _enemyDefeat.duration = Duration(milliseconds: _reduceMotion ? 300 : 650);
    _heroDefeat.duration = Duration(milliseconds: _reduceMotion ? 300 : 650);
  }

  /// The effect clips that can be needed during this battle.
  Set<String> get _requiredEffectIds {
    final ids = <String>{CombatEffects.impactBurst.id};
    for (final character in <CombatCharacterDefinition?>[
      _heroCharacter,
      _enemyCharacter,
    ]) {
      if (character == null) continue;
      final archetype = character.archetype;
      for (final id in <String?>[
        archetype.approachEffectId,
        archetype.projectileEffectId,
        archetype.impactEffectId,
        archetype.landingEffectId,
      ]) {
        if (id != null) ids.add(id);
      }
    }
    return ids;
  }

  /// Loads only the clips that this battle can possibly need.
  ///
  /// Loading is bounded by [_preloadTimeout]: a slow or missing asset falls
  /// back to the static artwork instead of blocking the lesson.
  Future<void> _preloadCombatAssets() async {
    _effectAssets.clear();
    if (LessonBattleArena.debugForceStaticFallback) {
      // Test hook: the static artwork renderer takes over.
      return;
    }
    final futures = <Future<void>>[
      _loadClip(_heroCharacter.attack, (asset) => _heroAttackClip = asset),
      _loadClip(_heroCharacter.hurt, (asset) => _heroHurtClip = asset),
    ];
    final enemy = _enemyCharacter;
    if (enemy != null) {
      futures
        ..add(_loadClip(enemy.attack, (asset) => _enemyAttackClip = asset))
        ..add(_loadClip(enemy.hurt, (asset) => _enemyHurtClip = asset));
    }
    for (final effectId in _requiredEffectIds) {
      futures.add(_loadEffect(effectId));
    }
    await Future.wait(futures);
  }

  Future<void> _loadClip(
    CombatMoveDefinition move,
    void Function(SpriteSheetAsset asset) assign,
  ) async {
    try {
      final asset = await SpriteSheetCache.load(
        move.metadataAsset,
        imagePath: move.spriteAsset,
      );
      assign(asset);
    } catch (_) {
      // A missing or corrupt optional sheet falls back to the static
      // renderer. The runtime assets themselves are verified by tests.
    }
  }

  Future<void> _loadEffect(String effectId) async {
    final definition = CombatEffects.byId[effectId];
    if (definition == null) return;
    try {
      final asset = await SpriteSheetCache.load(
        definition.metadataAsset,
        imagePath: definition.spriteAsset,
      );
      _effectAssets[effectId] = asset;
    } catch (_) {
      // The procedural effect remains available as a fallback.
    }
  }

  void heroAttack() {
    unawaited(runHeroAttack());
  }

  void enemyAttack() {
    unawaited(runEnemyAttack());
  }

  /// Plays exactly one accepted correct-answer combat sequence.
  ///
  /// [validatedCorrectAnswers]/[enemyHpRemaining] come from authoritative
  /// lesson state. Enemy HP changes only at the impact frame, never at the
  /// start of the animation.
  Future<void> runHeroAttack({
    int? validatedCorrectAnswers,
    int? enemyHpRemaining,
    bool applyDamage = true,
  }) async {
    if (_sequenceRunning) return;
    _sequenceRunning = true;
    _sequenceStarted = false;
    debugHeroAttackCount++;
    debugLastAction = 'heroAttack';
    debugSequence = 'heroAttack';
    _pendingDamage = applyDamage;
    if (enemyHpRemaining != null) {
      _pendingValidatedEnemyHpRemaining = enemyHpRemaining.clamp(0, _enemyHpMaxValue);
    } else if (validatedCorrectAnswers != null) {
      _pendingValidatedEnemyHpRemaining = (_enemyHpMaxValue - validatedCorrectAnswers).clamp(0, _enemyHpMaxValue);
    } else {
      _pendingValidatedEnemyHpRemaining = _validatedEnemyHpRemaining;
    }

    try {
      await _waitForPreload();
      if (!mounted) return;
      if (_heroAttackClip != null) {
        await _runSheetSequence(
          attackerCharacter: _heroCharacter,
          attacker: _heroAttackClip!,
          defenderCharacter: _enemyCharacter,
          defender: _enemyHurtClip,
          heroAttacking: true,
        );
      } else {
        await _runFallbackHeroSequence();
      }
    } catch (_) {
      // A sheet failure falls back to the static renderer, but only when no
      // animation has played yet so a round is never duplicated.
      if (mounted && !_sequenceStarted) {
        await _runFallbackHeroSequence();
      }
    } finally {
      if (mounted) {
        setState(() {
          // Fallback: if impact callback was missed, never leave displayed HP stale.
          if (_pendingDamage &&
              _validatedEnemyHpRemaining < _displayedEnemyHpRemaining) {
            _displayedEnemyHpRemaining = _validatedEnemyHpRemaining;
            debugDisplayedCorrectAnswers =
                (_enemyHpMaxValue - _displayedEnemyHpRemaining)
                    .clamp(0, _enemyHpMaxValue);
          }
          _pendingDamage = false;
          _sequenceRunning = false;
          _heroClip = null;
          _enemyClip = null;
          _heroMove = null;
          _enemyMove = null;
          debugSequence = 'none';
        });
      }
    }
  }

  /// Plays exactly one accepted incorrect-answer combat sequence. It never
  /// changes health, XP or progression state.
  Future<void> runEnemyAttack() async {
    if (_sequenceRunning) return;
    _sequenceRunning = true;
    _sequenceStarted = false;
    debugEnemyAttackCount++;
    debugLastAction = 'enemyAttack';
    debugSequence = 'enemyAttack';
    _pendingDamage = false;

    try {
      await _waitForPreload();
      if (!mounted) return;
      final enemy = _enemyCharacter;
      if (enemy != null && _enemyAttackClip != null) {
        await _runSheetSequence(
          attackerCharacter: enemy,
          attacker: _enemyAttackClip!,
          defenderCharacter: _heroCharacter,
          defender: _heroHurtClip,
          heroAttacking: false,
        );
      } else {
        await _runFallbackEnemySequence();
      }
    } catch (_) {
      if (mounted && !_sequenceStarted) {
        await _runFallbackEnemySequence();
      }
    } finally {
      if (mounted) {
        setState(() {
          _sequenceRunning = false;
          _heroClip = null;
          _enemyClip = null;
          _heroMove = null;
          _enemyMove = null;
          debugSequence = 'none';
        });
      }
    }
  }

  /// The maximum time the battle waits for optional clips.
  static const Duration _preloadTimeout = Duration(milliseconds: 600);

  /// Timer that bounds the preload wait.
  Timer? _preloadTimer;

  /// Completer used to release a waiting preload when the arena is disposed.
  Completer<void>? _preloadWaiter;

  /// Waits a short, bounded amount of time for the optional clip bundle.
  ///
  /// The battle never stalls when an asset is slow or missing: the static
  /// renderer takes over instead. The timeout timer is owned by this state
  /// so it can be cancelled when the lesson is left, which keeps the
  /// widget tree free of pending timers.
  Future<void> _waitForPreload() async {
    final preload = _preloadFuture;
    if (preload == null) return;
    final waiter = Completer<void>();
    _preloadWaiter = waiter;
    final timer = Timer(_preloadTimeout, () {
      if (!waiter.isCompleted) waiter.complete();
    });
    _preloadTimer = timer;
    try {
      await Future.any<void>(<Future<void>>[
        preload.then<void>((_) {}, onError: (Object _) {}),
        waiter.future,
      ]);
    } finally {
      timer.cancel();
      if (identical(_preloadTimer, timer)) _preloadTimer = null;
      if (identical(_preloadWaiter, waiter)) _preloadWaiter = null;
    }
  }

  /// Runs one attacker clip followed by the matching defender reaction.
  ///
  /// The attacker sheet owns the battle impact. For a melee move the impact
  /// frame starts the defender reaction, the effects and the HP change. For
  /// a ranged move the impact frame only releases the projectile; the
  /// defender reacts when the projectile arrives.
  Future<void> _runSheetSequence({
    required CombatCharacterDefinition attackerCharacter,
    required SpriteSheetAsset attacker,
    required CombatCharacterDefinition? defenderCharacter,
    required SpriteSheetAsset? defender,
    required bool heroAttacking,
  }) async {
    final generation = ++_sequenceGeneration;
    _sheetImpactTriggered = false;
    _projectileReleased = false;
    _approachEffectSpawned = false;
    _attackerIsHero = heroAttacking;
    _sequenceStarted = true;
    _activeArchetype = attackerCharacter.archetype;

    final attackerDone = Completer<void>();
    final defenderDone = Completer<void>();
    final impactDone = Completer<void>();
    _sheetAttackerDone = attackerDone;
    _sheetDefenderDone = defenderDone;
    _sheetImpactDone = impactDone;

    setState(() {
      _clearEffects();
      if (heroAttacking) {
        _heroClip = attacker;
        _heroMove = attackerCharacter.attack;
        _heroClipRole = _ClipRole.attack;
        _heroClipSignal++;
        _enemyClip = null;
        _enemyMove = null;
        _enemyClipSignal++;
      } else {
        _enemyClip = attacker;
        _enemyMove = attackerCharacter.attack;
        _enemyClipRole = _ClipRole.attack;
        _enemyClipSignal++;
        _heroClip = null;
        _heroMove = null;
        _heroClipSignal++;
      }
    });

    if (defender == null) {
      // There is no reaction clip to wait for, so the defender phase is
      // already finished. Without this the round would never complete.
      _completeSheetPhase(_SheetPhase.defender);
    }

    await attackerDone.future;
    if (!mounted || generation != _sequenceGeneration) return;

    if (attackerCharacter.archetype.isRanged) {
      if (!_projectileReleased) {
        // The clip never reached its release cue: react immediately so the
        // round can never stall.
        _triggerSheetImpact(generation, heroAttacking: heroAttacking);
      } else {
        await impactDone.future.timeout(
          const Duration(milliseconds: 2000),
          onTimeout: () {
            _triggerSheetImpact(generation, heroAttacking: heroAttacking);
          },
        );
      }
    } else if (!_sheetImpactTriggered) {
      _triggerSheetImpact(generation, heroAttacking: heroAttacking);
    }
    await defenderDone.future;
  }

  void _completeSheetPhase(_SheetPhase phase) {
    final completer = switch (phase) {
      _SheetPhase.attack => _sheetAttackerDone,
      _SheetPhase.defender => _sheetDefenderDone,
    };
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  /// Handles the attacker's impact frame.
  ///
  /// Melee moves trigger the battle impact immediately. Ranged moves release
  /// the projectile and let the projectile arrival trigger the impact.
  void _handleAttackerImpact(int generation, {required bool heroAttacking}) {
    if (!_sequenceRunning || generation != _sequenceGeneration) return;
    if (_sheetImpactTriggered) return;
    final archetype = _activeArchetype;
    if (archetype != null && archetype.isRanged) {
      _releaseProjectile(generation, heroAttacking: heroAttacking);
      return;
    }
    _triggerSheetImpact(generation, heroAttacking: heroAttacking);
  }

  void _triggerSheetImpact(int generation, {required bool heroAttacking}) {
    if (!_sequenceRunning || generation != _sequenceGeneration) return;
    if (_sheetImpactTriggered) return;
    _sheetImpactTriggered = true;
    _lastImpactWasHeroAttack = heroAttacking;

    final defender = heroAttacking ? _enemyHurtClip : _heroHurtClip;
    if (defender != null) {
      setState(() {
        if (heroAttacking) {
          _enemyClip = defender;
          _enemyMove = _enemyCharacter?.hurt;
          _enemyClipRole = _ClipRole.hurt;
          _enemyClipSignal++;
        } else {
          _heroClip = defender;
          _heroMove = _heroCharacter.hurt;
          _heroClipRole = _ClipRole.hurt;
          _heroClipSignal++;
        }
      });
    }
    _triggerImpact(heroAttacking: heroAttacking);
    _spawnImpactEffects(heroAttacking: heroAttacking);
    final impactDone = _sheetImpactDone;
    if (impactDone != null && !impactDone.isCompleted) {
      impactDone.complete();
    }
  }

  /// Releases the archetype's travelling projectile at the release cue.
  void _releaseProjectile(int generation, {required bool heroAttacking}) {
    if (!_sequenceRunning || generation != _sequenceGeneration) return;
    if (_projectileReleased) return;
    _projectileReleased = true;

    final archetype = _activeArchetype;
    final effectId = archetype?.projectileEffectId;
    if (effectId == null) {
      _triggerSheetImpact(generation, heroAttacking: heroAttacking);
      return;
    }

    final metrics = _lastMetrics;
    final from = heroAttacking
        ? Offset(
            metrics.heroCenterX + metrics.heroWidth * 0.42,
            metrics.groundY - metrics.heroHeight * 0.55,
          )
        : Offset(
            metrics.enemyCenterX - metrics.enemyWidth * 0.42,
            metrics.groundY - metrics.enemyHeight * 0.55,
          );
    final to = heroAttacking
        ? Offset(
            metrics.enemyCenterX - metrics.enemyWidth * 0.34,
            metrics.groundY - metrics.enemyHeight * 0.5,
          )
        : Offset(
            metrics.heroCenterX + metrics.heroWidth * 0.34,
            metrics.groundY - metrics.heroHeight * 0.5,
          );

    final spawned = _spawnEffect(
      effectId: effectId,
      position: from,
      endPosition: to,
      flipX: !heroAttacking,
      stageHeight: heroAttacking ? metrics.heroHeight : metrics.enemyHeight,
      onComplete: () {
        _triggerSheetImpact(generation, heroAttacking: heroAttacking);
      },
    );
    if (!spawned) {
      // Without a projectile clip the defender still has to react, so the
      // impact happens at the release cue instead.
      _triggerSheetImpact(generation, heroAttacking: heroAttacking);
    }
  }

  Future<void> _runFallbackHeroSequence() async {
    _fallbackImpactTriggered = false;
    _sequenceStarted = true;
    try {
      await _fallbackHero.forward(from: 0).orCancel;
    } on TickerCanceled {
      // The lesson was left while the fallback was playing.
    }
  }

  Future<void> _runFallbackEnemySequence() async {
    _fallbackImpactTriggered = false;
    _sequenceStarted = true;
    try {
      await _fallbackEnemy.forward(from: 0).orCancel;
    } on TickerCanceled {
      // The lesson was left while the fallback was playing.
    }
  }

  void _handleFallbackHeroTick() {
    if (_fallbackImpactTriggered || _fallbackHero.value < 0.52) return;
    _fallbackImpactTriggered = true;
    _lastImpactWasHeroAttack = true;
    _triggerImpact(heroAttacking: true);
  }

  void _handleFallbackEnemyTick() {
    if (_fallbackImpactTriggered || _fallbackEnemy.value < 0.56) return;
    _fallbackImpactTriggered = true;
    _lastImpactWasHeroAttack = false;
    _triggerImpact(heroAttacking: false);
  }

  void _triggerImpact({required bool heroAttacking}) {
    if (!mounted) return;
    debugImpactCount++;
    setState(() {
      _lastImpactWasHeroAttack = heroAttacking;
      if (_pendingDamage &&
          _pendingValidatedEnemyHpRemaining < _displayedEnemyHpRemaining) {
        _displayedEnemyHpRemaining = _pendingValidatedEnemyHpRemaining;
        debugDisplayedCorrectAnswers = (_enemyHpMaxValue - _displayedEnemyHpRemaining).clamp(0, _enemyHpMaxValue);
      }
      if (!_reduceMotion) _reaction.forward(from: 0);
    });
  }

  /// Spawns the impact burst plus the archetype's own impact embellishment.
  void _spawnImpactEffects({required bool heroAttacking}) {
    if (_reduceMotion) return;
    final metrics = _lastMetrics;
    final archetype = _activeArchetype;
    final contact = _impactPoint(metrics, heroAttacking: heroAttacking);
    final defenderStage = heroAttacking
        ? metrics.enemyHeight
        : metrics.heroHeight;
    final attackerStage = heroAttacking
        ? metrics.heroHeight
        : metrics.enemyHeight;

    _spawnEffect(
      effectId: CombatEffects.impactBurst.id,
      position: contact,
      stageHeight: defenderStage,
    );

    final impactEffectId = archetype?.impactEffectId;
    if (impactEffectId != null) {
      final defenderFeet = heroAttacking
          ? Offset(metrics.enemyCenterX, metrics.groundY - 4)
          : Offset(metrics.heroCenterX, metrics.groundY - 4);
      final position = impactEffectId == CombatEffects.shockwave.id
          ? defenderFeet
          : contact;
      _spawnEffect(
        effectId: impactEffectId,
        position: position,
        stageHeight: defenderStage,
      );
    }

    final landingEffectId = archetype?.landingEffectId;
    if (landingEffectId != null) {
      final feet = heroAttacking
          ? Offset(metrics.heroCenterX, metrics.groundY - 4)
          : Offset(metrics.enemyCenterX, metrics.groundY - 4);
      _spawnEffect(
        effectId: landingEffectId,
        position: feet,
        flipX: !heroAttacking,
        stageHeight: attackerStage,
      );
    }
  }

  /// Spawns the ground dust that trails a closing attack.
  void _spawnApproachEffect() {
    final archetype = _activeArchetype;
    final effectId = archetype?.approachEffectId;
    if (effectId == null || _reduceMotion) return;
    final metrics = _lastMetrics;
    final position = _attackerIsHero
        ? Offset(
            metrics.heroCenterX - metrics.heroWidth * 0.34,
            metrics.groundY - 4,
          )
        : Offset(
            metrics.enemyCenterX + metrics.enemyWidth * 0.34,
            metrics.groundY - 4,
          );
    _spawnEffect(
      effectId: effectId,
      position: position,
      flipX: !_attackerIsHero,
      stageHeight: _attackerIsHero
          ? _lastMetrics.heroHeight
          : _lastMetrics.enemyHeight,
    );
  }

  /// Adds a combat effect to the battlefield.
  ///
  /// Returns `false` when the effect clip is not available, so the caller
  /// can fall back to the procedural effect or an immediate impact.
  bool _spawnEffect({
    required String effectId,
    required Offset position,
    Offset? endPosition,
    bool flipX = false,
    double? stageHeight,
    VoidCallback? onComplete,
  }) {
    if (_reduceMotion) return false;
    final definition = CombatEffects.byId[effectId];
    final asset = _effectAssets[effectId];
    if (definition == null || asset == null) return false;

    final size = (stageHeight ?? _lastMetrics.heroHeight) * definition.scale;
    final instance = _EffectInstance(
      id: effectId,
      asset: asset,
      position: position,
      endPosition: endPosition,
      size: Size.square(size),
      flipX: flipX,
    );
    if (!mounted) return false;
    setState(() {
      _effects.add(instance);
      _effectCallbacks[instance] = onComplete;
    });
    return true;
  }

  /// Callbacks of the currently playing effects.
  final Map<_EffectInstance, VoidCallback?> _effectCallbacks =
      <_EffectInstance, VoidCallback?>{};

  void _removeEffect(_EffectInstance instance) {
    if (!mounted) {
      _effectCallbacks.remove(instance);
      return;
    }
    setState(() {
      _effects.remove(instance);
    });
    final callback = _effectCallbacks.remove(instance);
    callback?.call();
  }

  void _clearEffects() {
    if (_effects.isEmpty) {
      _effectCallbacks.clear();
      return;
    }
    _effects.clear();
    _effectCallbacks.clear();
  }

  /// Watches the attacker timeline so the ground dust starts exactly when
  /// the approach begins.
  void _handleAttackerFrameChanged(SpriteSheetPlaybackState state) {
    if (_approachEffectSpawned) return;
    final archetype = _activeArchetype;
    if (archetype == null || archetype.approachEffectId == null) return;
    final clip = _attackerIsHero ? _heroClip : _enemyClip;
    if (clip == null) return;
    final total = clip.metadata.totalDuration;
    if (total <= Duration.zero) return;
    final impact = clip.metadata.impactTime ?? total;
    final approachStart = impact.inMicroseconds * archetype.anticipationRatio;
    if (state.elapsed.inMicroseconds >= approachStart) {
      _approachEffectSpawned = true;
      _spawnApproachEffect();
    }
  }

  Future<void> playEnemyDefeat() async {
    if (_sequenceRunning) return;
    debugLastAction = 'enemyDefeat';
    _fallbackHero.stop();
    _fallbackEnemy.stop();
    await _playDefeat(_enemyDefeat);
  }

  Future<void> playHeroDefeat() async {
    if (_sequenceRunning) return;
    debugLastAction = 'heroDefeat';
    _fallbackHero.stop();
    _fallbackEnemy.stop();
    await _playDefeat(_heroDefeat);
  }

  Future<void> _playDefeat(AnimationController controller) async {
    if (!mounted) return;
    try {
      await controller.forward(from: 0).orCancel;
    } on TickerCanceled {
      // Left the lesson or restarted: silently abandon the sequence.
    }
  }

  @override
  void dispose() {
    _fallbackHero.removeListener(_handleFallbackHeroTick);
    _fallbackEnemy.removeListener(_handleFallbackEnemyTick);
    // Cancel the bounded preload wait so no timer outlives the widget tree.
    _preloadTimer?.cancel();
    _preloadTimer = null;
    final preloadWaiter = _preloadWaiter;
    _preloadWaiter = null;
    if (preloadWaiter != null && !preloadWaiter.isCompleted) {
      preloadWaiter.complete();
    }
    // Release anyone waiting on a sheet phase so navigation never leaves a
    // pending combat future behind.
    _completeSheetPhase(_SheetPhase.attack);
    _completeSheetPhase(_SheetPhase.defender);
    final impactDone = _sheetImpactDone;
    if (impactDone != null && !impactDone.isCompleted) {
      impactDone.complete();
    }
    _effects.clear();
    _effectCallbacks.clear();
    _entrance.dispose();
    _fallbackHero.dispose();
    _fallbackEnemy.dispose();
    _reaction.dispose();
    _enemyDefeat.dispose();
    _heroDefeat.dispose();
    _attackerSheetController.dispose();
    _defenderSheetController.dispose();
    super.dispose();
  }

  _CombatFrame _fallbackFrame(
    AnimationController controller, {
    required CombatArchetypeDefinition archetype,
    required double distance,
    required double direction,
  }) {
    final t = controller.value;
    if (t == 0) return _CombatFrame.idle;
    final anticipation = Curves.easeOut.transform(_phase(t, 0, 0.18));
    final acceleration = Curves.easeIn.transform(_phase(t, 0.18, 0.45));
    final impact = _phase(t, 0.45, 0.6);
    final recovery = Curves.easeOut.transform(_phase(t, 0.65, 1));
    if (archetype.closesDistance) {
      return _CombatFrame(
        dx:
            -4 * direction * anticipation +
            direction * distance * acceleration -
            direction * distance * recovery,
        dy: -3 * anticipation,
        flash: impact > 0 && impact < 1 ? 0.35 : 0,
      );
    }
    return _CombatFrame(
      dy: -4 * anticipation,
      flash: impact > 0 && impact < 1 ? 0.25 : 0,
    );
  }

  /// The horizontal offset of the attacking character.
  ///
  /// The movement is driven by the same controller as the sprite frames, so
  /// the dash, the frames and the impact always share one clock.
  double _attackerOffset({
    required SpriteSheetAsset clip,
    required CombatArchetypeDefinition archetype,
    required double direction,
    required double distance,
  }) {
    if (!archetype.closesDistance || distance <= 0) return 0;
    final total = clip.metadata.totalDuration;
    if (total <= Duration.zero) return 0;
    final impact = clip.metadata.impactTime ?? total;
    final elapsed = _attackerSheetController.elapsed.inMicroseconds;
    final t = elapsed / total.inMicroseconds;
    final i = impact.inMicroseconds / total.inMicroseconds;
    final motionScale = _reduceMotion ? 0.2 : 1;

    final approachStart = i * archetype.anticipationRatio;
    final holdEnd = math.min(1.0, i + archetype.holdFraction);
    final lean = archetype.anticipationLean;

    if (t <= approachStart) {
      return -lean * direction * _phase(t, 0, approachStart) * motionScale;
    }
    if (t < i) {
      final curve = archetype.approachCurve == CombatApproachCurve.accelerate
          ? Curves.easeInCubic
          : Curves.easeOutCubic;
      final progress = curve.transform(_phase(t, approachStart, i));
      return _lerp(-lean * direction, direction * distance, progress) *
          motionScale;
    }
    if (t < holdEnd) return direction * distance * motionScale;
    final recovery = Curves.easeInOutCubic.transform(_phase(t, holdEnd, 1));
    return _lerp(direction * distance, 0, recovery) * motionScale;
  }

  /// The extra vertical offset of the attacking character.
  double _attackerVerticalOffset({
    required SpriteSheetAsset clip,
    required CombatArchetypeDefinition archetype,
  }) {
    if (archetype.verticalLiftFraction == 0) return 0;
    final total = clip.metadata.totalDuration;
    if (total <= Duration.zero) return 0;
    final impact = clip.metadata.impactTime ?? total;
    final t =
        _attackerSheetController.elapsed.inMicroseconds / total.inMicroseconds;
    final i = impact.inMicroseconds / total.inMicroseconds;
    final lift = archetype.verticalLiftFraction;
    if (t <= i) {
      return lift * math.sin(_phase(t, 0, i) * math.pi / 2);
    }
    final holdEnd = math.min(1.0, i + archetype.holdFraction);
    return lift * (1 - _phase(t, i, holdEnd));
  }

  /// How high the ground shadow rises while the attacker is airborne.
  double _attackerShadowLift({
    required SpriteSheetAsset clip,
    required CombatArchetypeDefinition archetype,
  }) {
    final peak = archetype.shadowLiftFraction;
    if (peak == 0) return 0;
    final total = clip.metadata.totalDuration;
    if (total <= Duration.zero) return 0;
    final impact = clip.metadata.impactTime ?? total;
    final t =
        _attackerSheetController.elapsed.inMicroseconds / total.inMicroseconds;
    final i = impact.inMicroseconds / total.inMicroseconds;
    final approachStart = i * archetype.anticipationRatio;
    final peakAt = math.min(1.0, i * 0.78);
    if (t < approachStart) return 0;
    if (t < peakAt) {
      return peak * Curves.easeOut.transform(_phase(t, approachStart, peakAt));
    }
    if (t < i) return peak * (1 - 0.7 * _phase(t, peakAt, i));
    return peak * 0.3 * (1 - _phase(t, i, math.min(1.0, i + 0.1)));
  }

  @override
  Widget build(BuildContext context) {
    final maxHp = _enemyHpMaxValue <= 0 ? 1 : _enemyHpMaxValue;
    final enemyHealth = _displayedEnemyHpRemaining.clamp(0, maxHp) / maxHp;

    return SizedBox(
      height: widget.height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showStatusRow)
            _BattleStatusRow(
              heroName: _heroDisplayName,
              enemyName: widget.enemy?.name ?? 'Enemy',
              statusLabel: widget.statusLabel,
              reviewingMistakes: widget.reviewingMistakes,
              enemyHealth: enemyHealth,
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final metrics = _BattleMetrics.from(
                  Size(constraints.maxWidth, constraints.maxHeight),
                  hero: _heroCharacter,
                  enemy: _enemyCharacter,
                  groundLineFactor: widget.groundLineFactor,
                );
                _lastMetrics = metrics;

                return AnimatedBuilder(
                  animation: Listenable.merge([
                    _entrance,
                    _fallbackHero,
                    _fallbackEnemy,
                    _reaction,
                    _enemyDefeat,
                    _heroDefeat,
                    _attackerSheetController,
                    _defenderSheetController,
                  ]),
                  builder: (context, _) {
                    // Every value below is sampled inside the animation
                    // builder so the dash, recoil, flash and impact effects
                    // follow the animation clock frame by frame.
                    final fallbackHero = _fallbackFrame(
                      _fallbackHero,
                      archetype: _heroCharacter.archetype,
                      distance: metrics.heroApproachDistance,
                      direction: 1,
                    );
                    final fallbackEnemy = _fallbackFrame(
                      _fallbackEnemy,
                      archetype:
                          _enemyCharacter?.archetype ??
                          CombatArchetypes.travelerDash,
                      distance: metrics.enemyApproachDistance,
                      direction: -1,
                    );
                    final heroSheetDx = _heroSheetOffset(metrics);
                    final enemySheetDx = _enemySheetOffset(metrics);
                    final heroSheetActive =
                        _heroClip != null && _heroClipRole == _ClipRole.attack;
                    final enemySheetActive =
                        _enemyClip != null &&
                        _enemyClipRole == _ClipRole.attack;
                    final heroDx = heroSheetActive
                        ? heroSheetDx
                        : fallbackHero.dx;
                    final enemyDx = enemySheetActive
                        ? enemySheetDx
                        : fallbackEnemy.dx;
                    final reaction = _reaction.value;
                    final reactionWave = math.sin(reaction * math.pi);
                    final targetRecoil = _lastImpactWasHeroAttack
                        ? -8 * reactionWave
                        : 7 * reactionWave;
                    final finalHeroDx =
                        heroDx + (_lastImpactWasHeroAttack ? 0 : targetRecoil);
                    final finalEnemyDx =
                        enemyDx + (_lastImpactWasHeroAttack ? targetRecoil : 0);
                    final entrance = Curves.easeOutCubic.transform(
                      _entrance.value,
                    );
                    final heroDefeat = Curves.easeIn.transform(
                      _heroDefeat.value,
                    );
                    final enemyDefeat = Curves.easeIn.transform(
                      _enemyDefeat.value,
                    );
                    final hitOpacity = _reduceMotion
                        ? 0.0
                        : (1 - reaction).clamp(0.0, 1.0) * 0.72;

                    final contact = _contactPoint(
                      metrics,
                      heroDx: finalHeroDx,
                      enemyDx: finalEnemyDx,
                    );
                    debugContactPoint = contact;
                    final heroCenter = metrics.heroCenterX + finalHeroDx;
                    final enemyCenter = metrics.enemyCenterX + finalEnemyDx;
                    final heroLift = _heroLift(metrics);
                    final enemyLift = _enemyLift(metrics);

                    return Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        if (widget.showBackdrop) ...[
                          const Positioned.fill(child: PixelArenaBackdrop()),
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: metrics.groundHeight,
                            child: const PixelGroundPlatform(),
                          ),
                        ],
                        if (!widget.showStatusRow)
                          Positioned(
                            right: 8,
                            top: 8,
                            child: _EnemyHealthChip(enemyHealth: enemyHealth),
                          ),
                        Positioned(
                          left: heroCenter - metrics.heroShadowWidth / 2,
                          bottom: metrics.battleHeight - metrics.groundY - 2,
                          child: PixelGroundShadow(
                            width: metrics.heroShadowWidth,
                            scale: 1 - heroLift / 42,
                            opacity: 1 - heroLift / 55,
                          ),
                        ),
                        Positioned(
                          left: enemyCenter - metrics.enemyShadowWidth / 2,
                          bottom: metrics.battleHeight - metrics.groundY - 2,
                          child: PixelGroundShadow(
                            width: metrics.enemyShadowWidth,
                            scale: 1 - enemyLift / 38,
                            opacity: 1 - enemyLift / 48,
                          ),
                        ),
                        _buildHeroCharacter(
                          metrics: metrics,
                          centerX: heroCenter,
                          entrance: entrance,
                          defeat: heroDefeat,
                          hitOpacity: hitOpacity,
                          verticalOffset: heroSheetActive
                              ? _heroVerticalOffset(metrics)
                              : 0,
                        ),
                        _buildEnemyCharacter(
                          metrics: metrics,
                          centerX: enemyCenter,
                          entrance: entrance,
                          defeat: enemyDefeat,
                          hitOpacity: hitOpacity,
                          verticalOffset: enemySheetActive
                              ? _enemyVerticalOffset(metrics)
                              : 0,
                        ),
                        if (!_reduceMotion &&
                            !_hasEffect(CombatEffects.impactBurst.id) &&
                            reaction > 0 &&
                            reaction < 1)
                          Positioned(
                            key: const ValueKey('combat-impact-burst'),
                            left: contact.dx - 26,
                            bottom: metrics.battleHeight - contact.dy - 26,
                            child: PixelImpactBurst(progress: reaction),
                          ),
                        if (!_reduceMotion &&
                            !_hasEffect(CombatEffects.dashDust.id) &&
                            _showsProceduralDashDust)
                          Positioned(
                            key: const ValueKey('combat-dash-dust'),
                            left:
                                metrics.heroCenterX -
                                metrics.heroWidth / 2 -
                                26,
                            bottom: metrics.battleHeight - metrics.groundY - 4,
                            child: PixelDashDust(
                              progress: _dashDustProgress,
                              direction: 1,
                            ),
                          ),
                        if (!_reduceMotion &&
                            !_hasEffect(CombatEffects.landingDust.id) &&
                            !_lastImpactWasHeroAttack &&
                            reaction > 0 &&
                            reaction < 1)
                          Positioned(
                            key: const ValueKey('combat-landing-dust'),
                            left: enemyCenter - 32,
                            bottom: metrics.battleHeight - metrics.groundY - 5,
                            child: PixelLandingDust(progress: reaction),
                          ),
                        ..._buildEffectWidgets(),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  bool _hasEffect(String effectId) =>
      _effects.any((effect) => effect.id == effectId);

  List<Widget> _buildEffectWidgets() {
    final widgets = <Widget>[];
    for (final effect in _effects) {
      void onComplete() => _removeEffect(effect);
      if (effect.travelling) {
        widgets.add(
          Positioned.fill(
            key: ValueKey('combat-effect-${effect.id}'),
            child: IgnorePointer(
              child: CombatProjectileClip(
                asset: effect.asset,
                from: effect.position,
                to: effect.endPosition!,
                size: effect.size,
                flipX: effect.flipX,
                speed: _playbackSpeed,
                onComplete: onComplete,
              ),
            ),
          ),
        );
        continue;
      }
      widgets.add(
        Positioned(
          key: ValueKey(
            effect.id == CombatEffects.impactBurst.id
                ? 'combat-impact-burst'
                : 'combat-effect-${effect.id}',
          ),
          left: effect.position.dx - effect.size.width / 2,
          top: effect.position.dy - effect.size.height / 2,
          width: effect.size.width,
          height: effect.size.height,
          child: CombatEffectClip(
            asset: effect.asset,
            size: effect.size,
            speed: _playbackSpeed,
            flipX: effect.flipX,
            onComplete: onComplete,
          ),
        ),
      );
    }
    return widgets;
  }

  double _heroSheetOffset(_BattleMetrics metrics) {
    final clip = _heroClip;
    if (clip == null || _heroClipRole != _ClipRole.attack) return 0;
    return _attackerOffset(
      clip: clip,
      archetype: _heroCharacter.archetype,
      direction: 1,
      distance: metrics.heroApproachDistance,
    );
  }

  double _enemySheetOffset(_BattleMetrics metrics) {
    final clip = _enemyClip;
    if (clip == null || _enemyClipRole != _ClipRole.attack) return 0;
    final archetype = _enemyCharacter?.archetype;
    if (archetype == null) return 0;
    return _attackerOffset(
      clip: clip,
      archetype: archetype,
      direction: -1,
      distance: metrics.enemyApproachDistance,
    );
  }

  double _heroVerticalOffset(_BattleMetrics metrics) {
    final clip = _heroClip;
    if (clip == null || _heroClipRole != _ClipRole.attack) return 0;
    return _attackerVerticalOffset(
          clip: clip,
          archetype: _heroCharacter.archetype,
        ) *
        metrics.heroHeight;
  }

  double _enemyVerticalOffset(_BattleMetrics metrics) {
    final clip = _enemyClip;
    if (clip == null || _enemyClipRole != _ClipRole.attack) return 0;
    final archetype = _enemyCharacter?.archetype;
    if (archetype == null) return 0;
    return _attackerVerticalOffset(clip: clip, archetype: archetype) *
        metrics.enemyHeight;
  }

  double _heroLift(_BattleMetrics metrics) {
    final clip = _heroClip;
    if (clip == null || _heroClipRole != _ClipRole.attack) return 0;
    return _attackerShadowLift(
          clip: clip,
          archetype: _heroCharacter.archetype,
        ) *
        metrics.heroHeight;
  }

  double _enemyLift(_BattleMetrics metrics) {
    final clip = _enemyClip;
    if (clip == null || _enemyClipRole != _ClipRole.attack) return 0;
    final archetype = _enemyCharacter?.archetype;
    if (archetype == null) return 0;
    return _attackerShadowLift(clip: clip, archetype: archetype) *
        metrics.enemyHeight;
  }

  bool get _showsProceduralDashDust {
    final clip = _heroClip;
    if (clip == null || _heroClipRole != _ClipRole.attack) return false;
    final elapsed = _attackerSheetController.elapsed.inMilliseconds;
    return elapsed >= 180 &&
        elapsed <=
            (clip.metadata.impactTime ?? Duration.zero).inMilliseconds + 80;
  }

  double get _dashDustProgress {
    final clip = _heroClip;
    if (clip == null) return 0;
    final elapsed = _attackerSheetController.elapsed.inMilliseconds;
    return (elapsed / 180).clamp(0.0, 1.0);
  }

  String get _heroDisplayName => _heroCharacter.displayName;

  Widget _buildHeroCharacter({
    required _BattleMetrics metrics,
    required double centerX,
    required double entrance,
    required double defeat,
    required double hitOpacity,
    required double verticalOffset,
  }) {
    final opacity = entrance * (1 - 0.65 * defeat);
    final character = _heroCharacter;
    final role = _heroClipRole;
    final heroAttacking = _attackerIsHero;
    final clip = _heroClip;
    final boxHeight = clip == null
        ? metrics.heroHeight * character.idleScale
        : metrics.heroHeight;
    // The ground line belongs to the clip that is playing: an attack can
    // reach lower than the hurt pose, and every clip has to stand exactly
    // on the battlefield floor.
    final baseline = clip == null
        ? character.idleBaseline
        : (_heroMove?.groundBaseline ?? character.clipBaseline);
    final top = metrics.groundY - baseline * boxHeight + verticalOffset;
    return Positioned(
      left: centerX - metrics.heroWidth / 2 - 30 * (1 - entrance),
      top: top,
      width: metrics.heroWidth,
      height: boxHeight,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: defeat * 0.28,
          child: Transform.scale(
            scaleX: 1 - defeat * 0.25,
            scaleY: 1 - defeat * 0.45,
            child: _HitFlash(
              opacity: hitOpacity,
              child: clip == null
                  ? Image.asset(
                      character.idleAsset.isEmpty
                          ? heroSpriteAsset(widget.heroIndex, widget.heroLevel)
                          : character.idleAsset,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.none,
                      semanticLabel: _heroDisplayName,
                    )
                  : SpriteSheetPlayer(
                      key: ValueKey('hero-sprite-$_heroClipSignal'),
                      metadata: clip.metadata,
                      image: clip.image,
                      speed: _playbackSpeed,
                      size: Size(metrics.heroWidth, metrics.heroHeight),
                      controller: role == _ClipRole.attack
                          ? _attackerSheetController
                          : _defenderSheetController,
                      onImpactFrame: role == _ClipRole.attack
                          ? (_) => _handleAttackerImpact(
                              _sequenceGeneration,
                              heroAttacking: heroAttacking,
                            )
                          : null,
                      onFrameChanged: role == _ClipRole.attack
                          ? _handleAttackerFrameChanged
                          : null,
                      onComplete: () => _completeSheetPhase(
                        role == _ClipRole.attack
                            ? _SheetPhase.attack
                            : _SheetPhase.defender,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEnemyCharacter({
    required _BattleMetrics metrics,
    required double centerX,
    required double entrance,
    required double defeat,
    required double hitOpacity,
    required double verticalOffset,
  }) {
    final opacity = entrance * (1 - defeat);
    final character = _enemyCharacter;
    final role = _enemyClipRole;
    final heroAttacking = _attackerIsHero;
    final clip = _enemyClip;
    final idleAsset = character?.idleAsset ?? widget.enemy?.asset;
    final boxHeight = clip == null
        ? metrics.enemyHeight * (character?.idleScale ?? 1)
        : metrics.enemyHeight;
    final baseline = clip == null
        ? (character?.idleBaseline ?? 1)
        : (_enemyMove?.groundBaseline ?? character?.clipBaseline ?? 1);
    final top = metrics.groundY - baseline * boxHeight + verticalOffset;
    return Positioned(
      left: centerX - metrics.enemyWidth / 2 + 30 * (1 - entrance),
      top: top,
      width: metrics.enemyWidth,
      height: boxHeight,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: -defeat * 0.3,
          child: Transform.scale(
            scaleX: 1 + defeat * 0.2,
            scaleY: 1 - defeat * 0.45,
            child: _HitFlash(
              opacity: hitOpacity,
              child: clip == null
                  ? (idleAsset == null
                        ? const SizedBox.shrink()
                        : Image.asset(
                            idleAsset,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.none,
                            semanticLabel: widget.enemy?.name,
                          ))
                  : SpriteSheetPlayer(
                      key: ValueKey('enemy-sprite-$_enemyClipSignal'),
                      metadata: clip.metadata,
                      image: clip.image,
                      speed: _playbackSpeed,
                      size: Size(metrics.enemyWidth, metrics.enemyHeight),
                      controller: role == _ClipRole.attack
                          ? _attackerSheetController
                          : _defenderSheetController,
                      onImpactFrame: role == _ClipRole.attack
                          ? (_) => _handleAttackerImpact(
                              _sequenceGeneration,
                              heroAttacking: heroAttacking,
                            )
                          : null,
                      onFrameChanged: role == _ClipRole.attack
                          ? _handleAttackerFrameChanged
                          : null,
                      onComplete: () => _completeSheetPhase(
                        role == _ClipRole.attack
                            ? _SheetPhase.attack
                            : _SheetPhase.defender,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Offset _contactPoint(
    _BattleMetrics metrics, {
    required double heroDx,
    required double enemyDx,
  }) {
    if (_lastImpactWasHeroAttack) {
      final fist = metrics.heroCenterX + heroDx + metrics.heroWidth * 0.44;
      final slimeEdge =
          metrics.enemyCenterX + enemyDx - metrics.enemyWidth * 0.37;
      return Offset(
        _lerp(fist, slimeEdge, 0.5),
        metrics.groundY - metrics.heroHeight * 0.47,
      );
    }
    final slimeEdge =
        metrics.enemyCenterX + enemyDx - metrics.enemyWidth * 0.42;
    final heroEdge = metrics.heroCenterX + heroDx + metrics.heroWidth * 0.25;
    return Offset(
      _lerp(slimeEdge, heroEdge, 0.5),
      metrics.groundY - metrics.heroHeight * 0.5,
    );
  }

  Offset _impactPoint(_BattleMetrics metrics, {required bool heroAttacking}) {
    final heroDx = _heroSheetOffset(metrics);
    final enemyDx = _enemySheetOffset(metrics);
    final previous = _lastImpactWasHeroAttack;
    _lastImpactWasHeroAttack = heroAttacking;
    final point = _contactPoint(metrics, heroDx: heroDx, enemyDx: enemyDx);
    _lastImpactWasHeroAttack = previous;
    return point;
  }
}

class _BattleStatusRow extends StatelessWidget {
  const _BattleStatusRow({
    required this.heroName,
    required this.enemyName,
    required this.statusLabel,
    required this.reviewingMistakes,
    required this.enemyHealth,
  });

  final String heroName;
  final String enemyName;
  final String? statusLabel;
  final bool reviewingMistakes;
  final double enemyHealth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          SizedBox(
            width: 86,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                heroName.toUpperCase(),
                maxLines: 1,
                style: GlossaTypography.labelSmall.copyWith(
                  color: GlossaColors.blueNavy,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          const SizedBox(width: Spacing.xs),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                statusLabel ?? 'BATTLE',
                maxLines: 1,
                style: GlossaTypography.bodySmall.copyWith(
                  color: reviewingMistakes
                      ? GlossaColors.redAction
                      : GlossaColors.textSubtle,
                  fontWeight: reviewingMistakes ? FontWeight.w800 : null,
                ),
              ),
            ),
          ),
          const SizedBox(width: Spacing.xs),
          SizedBox(
            width: 96,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    enemyName.toUpperCase(),
                    maxLines: 1,
                    style: GlossaTypography.labelSmall.copyWith(
                      color: GlossaColors.blueNavy,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                SizedBox(
                  width: 82,
                  child: GlossaProgressBar(
                    progress: enemyHealth,
                    height: 7,
                    animationDuration: const Duration(milliseconds: 240),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact enemy health chip used when the arena is hosted inside the lesson
/// HUD.
///
/// The HUD owns the name pills, so the arena only contributes the health
/// indicator. It lives inside the arena widget, which keeps the bar in sync
/// with the impact frame instead of the raw answer count.
class _EnemyHealthChip extends StatelessWidget {
  const _EnemyHealthChip({required this.enemyHealth});

  final double enemyHealth;

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('enemy-hp-chip'),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: GlossaColors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: GlossaColors.blueNavy, width: 2),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'HP',
          style: GlossaTypography.labelSmall.copyWith(
            color: GlossaColors.blueNavy,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(width: 5),
        SizedBox(
          width: 58,
          child: _EnemyHpBar(
            progress: enemyHealth,
          ),
        ),
      ],
    ),
  );
}

/// Dedicated enemy HP bar (local to battle HUD).
///
/// Uses explicit inner sizing so the fill is always visible (the shared
/// GlossaProgressBar's border+padding can consume the full height at small
/// sizes). Fill shrinks right-to-left and is anchored left; the outer track
/// width stays fixed.
class _EnemyHpBar extends StatelessWidget {
  const _EnemyHpBar({required this.progress});

  final double progress;

  static const double _height = 10;
  static const double _border = 2;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = GlossaMotion.shouldReduceMotion(context);
    final target = progress.clamp(0.0, 1.0);
    return Container(
      key: const ValueKey('enemy-hp-bar-track'),
      height: _height,
      decoration: BoxDecoration(
        color: const Color(0xFFF3E7C2), // pale cream empty track (clear contrast)
        border: Border.all(color: GlossaColors.blueNavy, width: _border),
        borderRadius: BorderRadius.circular(_height / 2),
      ),
      clipBehavior: Clip.hardEdge,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: target),
        duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 240),
        curve: GlossaMotion.progress,
        builder: (context, value, _) {
          final v = value.clamp(0.0, 1.0);
          return Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              key: const ValueKey('enemy-hp-bar-fill'),
              widthFactor: v,
              heightFactor: 1.0,
              child: const ColoredBox(
                color: GlossaColors.redAction,
                child: SizedBox.expand(),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HitFlash extends StatelessWidget {
  const _HitFlash({required this.opacity, required this.child});

  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (opacity <= 0) return child;
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        GlossaColors.white.withValues(alpha: opacity.clamp(0.0, 0.8)),
        BlendMode.srcATop,
      ),
      child: child,
    );
  }
}

class _BattleMetrics {
  const _BattleMetrics({
    required this.battleHeight,
    required this.groundHeight,
    required this.groundY,
    required this.heroWidth,
    required this.heroHeight,
    required this.heroBaseline,
    required this.enemyWidth,
    required this.enemyHeight,
    required this.enemyBaseline,
    required this.heroCenterX,
    required this.enemyCenterX,
    required this.heroApproachDistance,
    required this.enemyApproachDistance,
    required this.heroShadowWidth,
    required this.enemyShadowWidth,
  });

  final double battleHeight;
  final double groundHeight;
  final double groundY;
  final double heroWidth;
  final double heroHeight;
  final double heroBaseline;
  final double enemyWidth;
  final double enemyHeight;
  final double enemyBaseline;
  final double heroCenterX;
  final double enemyCenterX;
  final double heroApproachDistance;
  final double enemyApproachDistance;
  final double heroShadowWidth;
  final double enemyShadowWidth;

  factory _BattleMetrics.from(
    Size size, {
    required CombatCharacterDefinition hero,
    CombatCharacterDefinition? enemy,
    double? groundLineFactor,
  }) {
    final width = size.width;
    final height = size.height;
    final groundHeight = 38.0;
    final heroHeight = math.min(140.0, math.max(92.0, height * 0.62));
    final heroWidth =
        heroHeight * hero.clipCanvasSize.width / hero.clipCanvasSize.height;
    final enemyHeight = math.min(112.0, math.max(78.0, height * 0.50));
    final enemyWidth = enemy == null
        ? enemyHeight
        : enemyHeight *
              enemy.clipCanvasSize.width /
              enemy.clipCanvasSize.height;
    final heroCenterX = math.max(heroWidth / 2 + 5, width * 0.25);
    final enemyCenterX = math.min(width - enemyWidth / 2 - 5, width * 0.75);
    final separation = math.max(0.0, enemyCenterX - heroCenterX);
    // A hosted arena aligns the ground line with the ground band of the
    // surrounding HUD; the standalone arena keeps its own platform.
    final groundY = groundLineFactor == null
        ? height - groundHeight
        : height * (1 - groundLineFactor.clamp(0.0, 0.9));

    return _BattleMetrics(
      battleHeight: height,
      groundHeight: groundHeight,
      groundY: groundY,
      heroWidth: heroWidth,
      heroHeight: heroHeight,
      heroBaseline: hero.clipBaseline,
      enemyWidth: enemyWidth,
      enemyHeight: enemyHeight,
      enemyBaseline: enemy?.clipBaseline ?? 1,
      heroCenterX: heroCenterX,
      enemyCenterX: enemyCenterX,
      heroApproachDistance: _approachDistance(
        archetype: hero.archetype,
        separation: separation,
        attackerHalfWidth: heroWidth / 2,
        defenderHalfWidth: enemyWidth / 2,
      ),
      enemyApproachDistance: _approachDistance(
        archetype: enemy?.archetype ?? CombatArchetypes.travelerDash,
        separation: separation,
        attackerHalfWidth: enemyWidth / 2,
        defenderHalfWidth: heroWidth / 2,
      ),
      heroShadowWidth: heroWidth * 0.62,
      enemyShadowWidth: enemyWidth * 0.68,
    );
  }

  /// How far the attacker closes the gap towards the defender.
  ///
  /// The distance is derived from the real battlefield geometry and the
  /// character bounds, so a narrow screen never produces an absurd dash and
  /// a wide screen never leaves the attacker out of reach.
  static double _approachDistance({
    required CombatArchetypeDefinition archetype,
    required double separation,
    required double attackerHalfWidth,
    required double defenderHalfWidth,
  }) {
    if (!archetype.closesDistance) return 0;
    final target = archetype.approachFraction * separation;
    final gap = separation - attackerHalfWidth - defenderHalfWidth;
    final maxDistance = math.max(
      0.0,
      gap + 0.6 * math.min(attackerHalfWidth, defenderHalfWidth),
    );
    return math.min(target, maxDistance);
  }
}
