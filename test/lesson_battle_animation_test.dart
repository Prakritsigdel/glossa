import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/core/animation/sprite_sheet_player.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/features/lessons/screens/lesson_runner_screen.dart';
import 'package:glossa_app/features/lessons/widgets/battle_combat.dart';
import 'package:glossa_app/features/lessons/widgets/battle_effects.dart';
import 'package:glossa_app/features/lessons/widgets/combat_animation_registry.dart';
import 'package:glossa_app/features/lessons/widgets/combat_choreography.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/models/demo_user.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';
import 'package:glossa_app/shared/repositories/backend_api.dart';

class _BattleApi extends BackendApi {
  _BattleApi({this.correct = true, this.passed = true});

  bool correct;
  bool passed;
  bool failAnswer = false;
  final List<Map<String, dynamic>> matchResponses = [];
  int answerCalls = 0;

  @override
  Future<String?> get token async => null;

  @override
  Future<Map<String, dynamic>> answerExercise(
    String lessonId,
    Map<String, dynamic> answer,
  ) async {
    answerCalls++;
    if (failAnswer) {
      throw const BackendException('Temporary network error');
    }
    if (matchResponses.isNotEmpty) return matchResponses.removeAt(0);
    return {
      'correct': correct,
      'is_final': true,
      'pair_correct': correct,
      'matched_pairs': <String, String>{},
      'xp_earned': correct ? 2 : 0,
      'mistake_count': 0,
      'correct_option_id': 'o1',
      'correct_answer': correct
          ? null
          : {'newari': 'नमस्ते', 'english': 'Hello'},
    };
  }

  @override
  Future<Map<String, dynamic>> submitAttempt(
    String lessonId, {
    List<Map<String, dynamic>> answers = const [],
    String? idempotencyKey,
  }) async => {
    'passed': passed,
    'correct_answers': passed ? 1 : 0,
    'total_questions': 1,
    'credited_xp': 12,
    'earned_xp': 12,
    'xp_max': 12,
    'already_completed': false,
    'stat_gains': <String, int>{},
    'hero_stats': <String, int>{},
    'results': <Map<String, dynamic>>[],
  };

  @override
  Future<Map<String, dynamic>> reviewQueue(
    String lessonId,
    String runId,
  ) async => {'review_queue': <String>[], 'corrected_exercise_ids': <String>[]};

  @override
  Future<List<Lesson>> lessons({String? courseId}) async => const [];
}

const _fillBlank = Exercise(
  id: 'L01-E01',
  type: ExerciseType.fillBlank,
  instruction: 'Fill in the blank',
  layout: {
    'tile': {'text': 'नमस्ते', 'roman': 'namaste'},
    'sentence': [
      {'text': 'Hello means'},
      {'blank': true},
    ],
  },
  options: [
    AnswerOption(id: 'o1', text: 'Hello'),
    AnswerOption(id: 'o2', text: 'Yes'),
  ],
);

const _match = Exercise(
  id: 'L01-M01',
  type: ExerciseType.matchWords,
  instruction: 'Match the words',
  options: [
    AnswerOption(id: 'd1', text: 'नमस्ते', isDevanagari: true),
    AnswerOption(id: 'e1', text: 'Hello'),
    AnswerOption(id: 'd2', text: 'हो', isDevanagari: true),
    AnswerOption(id: 'e2', text: 'Yes'),
  ],
);

LessonEnemy _enemy(String name) => LessonEnemy.byLessonId.values.firstWhere(
  (enemy) => enemy.name == name,
  orElse: () => throw StateError('Unknown test enemy $name'),
);

/// Decodes every character clip and every effect clip before the widget test
/// pumps.
///
/// `rootBundle`/image decoding is real asynchronous work, which the fake
/// async clock of a widget test cannot advance on its own. Warming the
/// [SpriteSheetCache] through [WidgetTester.runAsync] keeps the test focused
/// on frame timing instead of asset I/O. Warming the complete library also
/// proves that all 57 supplied clips decode without a single failure.
Future<void> _warmCombatSheets(WidgetTester tester) async {
  // Drop any stale entry first: a load that never completed inside the fake
  // async clock would otherwise be handed to the next warm-up and hang it.
  SpriteSheetCache.clearForTesting();
  await tester.runAsync(() async {
    for (final character in <CombatCharacterDefinition>[
      ...CombatAnimationRegistry.heroes,
      ...CombatAnimationRegistry.enemies,
    ]) {
      for (final move in <CombatMoveDefinition>[
        character.attack,
        character.hurt,
      ]) {
        await SpriteSheetCache.load(
          move.metadataAsset,
          imagePath: move.spriteAsset,
        );
      }
    }
    for (final effect in CombatEffects.byId.values) {
      await SpriteSheetCache.load(
        effect.metadataAsset,
        imagePath: effect.spriteAsset,
      );
    }
  });
}

/// Pumps in small steps until [condition] holds.
///
/// A widget test advances the fake clock in coarse jumps, so an animation
/// that starts on one frame only finishes on a later frame. Stepping keeps the
/// assertions independent of that scheduling detail.
/// Compares asset bytes after normalizing CRLF to LF.
///
/// Git checks out tracked text files with CRLF on this Windows workspace while
/// the untracked master prototypes are LF. Everything else in the byte stream
/// must still match exactly, so this keeps the asset-integrity assertion while
/// removing the checkout-only line-ending difference.
List<int> _normalizedBytes(File file) {
  final bytes = file.readAsBytesSync();
  final normalized = <int>[];
  for (var index = 0; index < bytes.length; index++) {
    if (bytes[index] == 13 &&
        index + 1 < bytes.length &&
        bytes[index + 1] == 10) {
      continue;
    }
    normalized.add(bytes[index]);
  }
  return normalized;
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxSteps = 40,
  Duration step = const Duration(milliseconds: 50),
}) async {
  for (var index = 0; index < maxSteps && !condition(); index++) {
    await tester.pump(step);
  }
}

Future<ProviderContainer> _pumpRunner(
  WidgetTester tester, {
  required _BattleApi api,
  List<Exercise> exercises = const [_fillBlank],
  String heroClassName = 'Traveler',
}) async {
  final container = ProviderContainer(
    overrides: [backendApiProvider.overrideWithValue(api)],
  );
  addTearDown(container.dispose);
  container.read(gameStateProvider.notifier).state = GameState(
    user: DemoUser(
      id: 'u1',
      name: 'Tester',
      email: 'tester@example.com',
      heroClassName: heroClassName,
      activeCourseId: 'en_new',
    ),
    isAuthenticated: true,
    lessons: const [],
    exercises: exercises,
    activeLessonId: 'L01',
    runId: 'run-1',
  );
  final router = GoRouter(
    initialLocation: '/run',
    routes: [
      GoRoute(path: '/run', builder: (_, _) => const LessonRunnerScreen()),
      GoRoute(
        path: '/level-up',
        builder: (_, _) => const Scaffold(body: Text('Level up reached')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await _warmCombatSheets(tester);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump(const Duration(milliseconds: 700));
  return container;
}

LessonBattleArenaState _arena(WidgetTester tester) =>
    tester.state<LessonBattleArenaState>(find.byType(LessonBattleArena));

Future<void> _answer(WidgetTester tester, {required bool correct}) async {
  await tester.tap(find.text(correct ? 'Hello' : 'Yes'));
  await tester.pump();
  await tester.tap(find.text('Check'));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  group('combat mappings', () {
    test('runtime bundle contains every supplied combat clip and effect', () {
      final animationDirectory = Directory('assets/combat_animations');
      final effectDirectory = Directory('assets/combat_effects');
      expect(animationDirectory.existsSync(), isTrue);
      expect(effectDirectory.existsSync(), isTrue);

      final animationFiles = animationDirectory
          .listSync()
          .whereType<File>()
          .map((file) => file.uri.pathSegments.last)
          .toSet();
      final effectFiles = effectDirectory
          .listSync()
          .whereType<File>()
          .map((file) => file.uri.pathSegments.last)
          .toSet();

      // 46 character clips and 11 effect clips, PNG + JSON only. No GIF
      // previews, contact sheets, documentation or tooling are bundled.
      expect(animationFiles, hasLength(92));
      expect(effectFiles, hasLength(22));
      for (final file in <String>{...animationFiles, ...effectFiles}) {
        expect(
          file.endsWith('.png') || file.endsWith('.json'),
          isTrue,
          reason: '$file must be a runtime asset',
        );
      }

      // Every runtime file is an unmodified copy of the master package,
      // allowing only the checkout-specific CRLF/LF difference.
      for (final file in animationFiles) {
        final master = File('art_prototypes/master_combat/$file');
        expect(master.existsSync(), isTrue, reason: master.path);
        expect(
          _normalizedBytes(File('assets/combat_animations/$file')),
          orderedEquals(_normalizedBytes(master)),
          reason: '$file must be copied without alteration',
        );
      }
      for (final file in effectFiles) {
        final master = File('art_prototypes/master_combat/effects/$file');
        expect(master.existsSync(), isTrue, reason: master.path);
        expect(
          _normalizedBytes(File('assets/combat_effects/$file')),
          orderedEquals(_normalizedBytes(master)),
          reason: '$file must be copied without alteration',
        );
      }

      // The physically approved prototype assets are still content-identical
      // to the approved exports, allowing only checkout line endings.
      for (final fileName in const [
        'traveler_attack.png',
        'traveler_attack.json',
        'traveler_hurt.png',
        'traveler_hurt.json',
        'slime_attack.png',
        'slime_attack.json',
        'slime_hurt.png',
        'slime_hurt.json',
      ]) {
        final source = File('art_prototypes/exports/$fileName');
        final runtime = File('assets/combat_animations/$fileName');
        expect(source.existsSync(), isTrue, reason: source.path);
        expect(
          _normalizedBytes(runtime),
          orderedEquals(_normalizedBytes(source)),
          reason: '$fileName must be copied without alteration',
        );
      }

      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('assets/combat_animations/'));
      expect(pubspec, contains('assets/combat_effects/'));
    });

    test('every hero variant and enemy resolves through the registry', () {
      expect(CombatAnimationRegistry.heroes, hasLength(8));
      expect(CombatAnimationRegistry.enemies, hasLength(15));
      expect(CombatAnimationRegistry.byId, hasLength(23));

      for (final heroClass in const [
        'Traveler',
        'Speaker',
        'Guardian',
        'Sage',
      ]) {
        for (final heroIndex in [0, 1]) {
          final hero = CombatAnimationRegistry.heroFor(
            heroIndex: heroIndex,
            heroClassName: heroClass,
            heroLevel: 1,
          );
          expect(hero.id, isNotEmpty);
          expect(hero.facing, CombatFacing.right);
          expect(hero.archetype.id, isNotEmpty);
          expect(File(hero.attack.spriteAsset).existsSync(), isTrue);
          expect(File(hero.attack.metadataAsset).existsSync(), isTrue);
          expect(File(hero.hurt.spriteAsset).existsSync(), isTrue);
          expect(File(hero.hurt.metadataAsset).existsSync(), isTrue);
          expect(File(hero.idleAsset).existsSync(), isTrue);
        }
      }

      for (final enemy in LessonEnemy.byLessonId.values) {
        final definition = CombatAnimationRegistry.enemyFor(enemy);
        expect(definition, isNotNull, reason: enemy.id);
        expect(definition!.facing, CombatFacing.left);
        expect(File(definition.attack.spriteAsset).existsSync(), isTrue);
        expect(File(definition.hurt.spriteAsset).existsSync(), isTrue);
        expect(File(definition.idleAsset).existsSync(), isTrue);
      }
    });

    test('hero classes resolve to distinct combat archetypes', () {
      expect(
        CombatAnimationRegistry.heroFor(
          heroIndex: 0,
          heroClassName: 'Traveler',
          heroLevel: 1,
        ).archetype,
        CombatArchetypes.travelerDash,
      );
      expect(
        CombatAnimationRegistry.heroFor(
          heroIndex: 0,
          heroClassName: 'Speaker',
          heroLevel: 3,
        ).archetype,
        CombatArchetypes.speakerOrb,
      );
      expect(
        CombatAnimationRegistry.heroFor(
          heroIndex: 0,
          heroClassName: 'Guardian',
          heroLevel: 5,
        ).archetype,
        CombatArchetypes.guardianSpear,
      );
      expect(
        CombatAnimationRegistry.heroFor(
          heroIndex: 0,
          heroClassName: 'Sage',
          heroLevel: 10,
        ).archetype,
        CombatArchetypes.sageBeam,
      );

      // Without a class name the evolution curve decides the archetype.
      expect(
        CombatAnimationRegistry.heroFor(
          heroIndex: 1,
          heroClassName: null,
          heroLevel: 1,
        ).archetype,
        CombatArchetypes.travelerDash,
      );
      expect(
        CombatAnimationRegistry.heroFor(
          heroIndex: 1,
          heroClassName: null,
          heroLevel: 4,
        ).archetype,
        CombatArchetypes.speakerOrb,
      );
      expect(
        CombatAnimationRegistry.heroFor(
          heroIndex: 1,
          heroClassName: null,
          heroLevel: 7,
        ).archetype,
        CombatArchetypes.guardianSpear,
      );
      expect(
        CombatAnimationRegistry.heroFor(
          heroIndex: 1,
          heroClassName: null,
          heroLevel: 12,
        ).archetype,
        CombatArchetypes.sageBeam,
      );
    });

    test('all fifteen enemies use one of the tuned archetypes', () {
      const expected = <String, CombatArchetypeDefinition>{
        'Green Slime': CombatArchetypes.slimeSlam,
        'Red Mushroom': CombatArchetypes.mushroomSpore,
        'Hungry Rat': CombatArchetypes.ratBite,
        'Grumpy Goblin': CombatArchetypes.goblinClub,
        'Bone Skeleton': CombatArchetypes.skeletonSlash,
        'Sand Scorpion': CombatArchetypes.scorpionTail,
        'Minotaur': CombatArchetypes.minotaurAxe,
        'Night Bat': CombatArchetypes.batSwoop,
        'Greedy Ghost': CombatArchetypes.ghostSpectral,
        'Little Imp': CombatArchetypes.impFireball,
        'Web Spider': CombatArchetypes.spiderWeb,
        'Medusa': CombatArchetypes.medusaBolt,
        'Cyclops': CombatArchetypes.cyclopsSlam,
        'Hydra': CombatArchetypes.hydraLunge,
        'Fog Titan': CombatArchetypes.titanStaff,
      };
      expect(LessonEnemy.byLessonId, hasLength(25));
      expect(
        LessonEnemy.byLessonId.values.map((enemy) => enemy.name).toSet(),
        hasLength(15),
      );
      for (final enemy in LessonEnemy.byLessonId.values) {
        final definition = CombatAnimationRegistry.enemyFor(enemy);
        expect(definition, isNotNull, reason: enemy.id);
        expect(
          definition!.archetype,
          expected[enemy.name],
          reason: '${enemy.name} archetype',
        );
      }
    });

    test('all eight victory Lottie assets resolve and exist on disk', () {
      const classes = ['Traveler', 'Speaker', 'Guardian', 'Sage'];
      final seen = <String>{};
      for (final heroClass in classes) {
        for (final heroIndex in [0, 1]) {
          final path = heroVictoryAsset(
            heroClassName: heroClass,
            heroIndex: heroIndex,
          );
          expect(File(path).existsSync(), isTrue, reason: path);
          expect(path, endsWith('.json'));
          seen.add(path);
        }
      }
      expect(seen, hasLength(8));
    });
  });

  group('arena lifecycle', () {
    testWidgets('entrance finishes and attacks never overlap', (tester) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(
            child: SizedBox(
              width: 320,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 1,
                heroClassName: 'Traveler',
                enemy: null,
                totalExercises: 3,
                correctAnswers: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);
      expect(arena.isAnimating, isFalse);

      arena.heroAttack();
      await tester.pump(const Duration(milliseconds: 150));
      final value = arena.debugHeroAttackCount;
      arena.heroAttack(); // ignored while the first attack runs
      arena.heroAttack();
      expect(value, 1);
      expect(arena.debugHeroAttackCount, 1);
      expect(arena.debugLastAction, 'heroAttack');
      await _pumpUntil(tester, () => !arena.isAnimating);
      expect(arena.isAnimating, isFalse);

      arena.enemyAttack();
      expect(arena.debugEnemyAttackCount, 1);
      await tester.pump();
      await _pumpUntil(tester, () => !arena.isAnimating);
      expect(arena.isAnimating, isFalse);
    });

    testWidgets('defeat sequences complete and dispose cleanly', (
      tester,
    ) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 320,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 3,
                heroClassName: 'Speaker',
                enemy: _enemy('Medusa'),
                totalExercises: 5,
                correctAnswers: 5,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);
      unawaited(arena.playEnemyDefeat());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      expect(arena.debugLastAction, 'enemyDefeat');
      expect(arena.isAnimating, isFalse);
      unawaited(arena.playHeroDefeat());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      expect(arena.debugLastAction, 'heroDefeat');
      expect(arena.isAnimating, isFalse);

      arena.heroAttack();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion shortens and simplifies effects', (
      tester,
    ) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Center(
              child: SizedBox(
                width: 320,
                child: LessonBattleArena(
                  heroIndex: 0,
                  heroLevel: 8,
                  heroClassName: 'Sage',
                  enemy: null,
                  totalExercises: 2,
                  correctAnswers: 0,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      final arena = _arena(tester);
      arena.heroAttack();
      await tester.pump();
      await _pumpUntil(tester, () => !arena.isAnimating);
      expect(arena.isAnimating, isFalse);
      expect(arena.debugHeroAttackCount, 1);
      expect(arena.debugImpactCount, 1);
      expect(
        arena.debugActiveEffectCount,
        0,
        reason: 'reduced motion must not spawn effect clips',
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('approved sprite combat', () {
    testWidgets('traveler impact updates enemy health at the impact frame', (
      tester,
    ) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 1,
                heroClassName: 'Traveler',
                enemy: _enemy('Green Slime'),
                totalExercises: 3,
                correctAnswers: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);

      final sequence = arena.runHeroAttack(validatedCorrectAnswers: 1);
      await tester.pump();

      // Step the sheet timeline until the attacker's impact frame is reached.
      var impactElapsed = Duration.zero;
      for (var step = 0; step < 20 && arena.debugImpactCount == 0; step++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (arena.debugImpactCount == 0) {
          expect(
            arena.debugEnemyHealth,
            1.0,
            reason: 'health must not change before the impact frame',
          );
        }
        impactElapsed = arena.debugAttackerElapsed;
      }

      expect(arena.debugImpactCount, 1);
      expect(
        impactElapsed,
        greaterThanOrEqualTo(const Duration(milliseconds: 360)),
        reason: 'the impact starts with frame 4 at 360ms',
      );
      expect(impactElapsed, lessThan(const Duration(milliseconds: 450)));
      expect(arena.debugEnemyHealth, closeTo(2 / 3, 0.001));
      await _pumpUntil(
        tester,
        () => find
            .byKey(const ValueKey('combat-impact-burst'))
            .evaluate()
            .isNotEmpty,
      );
      expect(find.byKey(const ValueKey('combat-impact-burst')), findsOneWidget);

      // The slime reaction starts on the impact frame and the round finishes.
      await _pumpUntil(
        tester,
        () => arena.debugDefenderElapsed > Duration.zero,
      );
      expect(arena.debugDefenderElapsed, greaterThan(Duration.zero));
      await _pumpUntil(tester, () => !arena.isAnimating);
      await sequence;
      expect(arena.debugImpactCount, 1, reason: 'exactly one impact per round');
      expect(arena.isAnimating, isFalse);
      expect(arena.debugHeroAttackCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'slime impact plays the traveler reaction without health loss',
      (tester) async {
        await _warmCombatSheets(tester);
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 360,
                child: LessonBattleArena(
                  heroIndex: 0,
                  heroLevel: 1,
                  heroClassName: 'Traveler',
                  enemy: _enemy('Green Slime'),
                  totalExercises: 1,
                  correctAnswers: 0,
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 700));
        final arena = _arena(tester);

        final sequence = arena.runEnemyAttack();
        await tester.pump();

        var impactElapsed = Duration.zero;
        for (var step = 0; step < 24 && arena.debugImpactCount == 0; step++) {
          await tester.pump(const Duration(milliseconds: 50));
          impactElapsed = arena.debugAttackerElapsed;
        }

        expect(arena.debugImpactCount, 1);
        expect(
          impactElapsed,
          greaterThanOrEqualTo(const Duration(milliseconds: 460)),
          reason: 'the slime impact starts with frame 5 at 460ms',
        );
        expect(impactElapsed, lessThan(const Duration(milliseconds: 550)));
        expect(
          arena.debugEnemyHealth,
          1.0,
          reason: 'an incorrect answer never drains enemy health',
        );

        await _pumpUntil(
          tester,
          () => arena.debugDefenderElapsed > Duration.zero,
        );
        expect(arena.debugDefenderElapsed, greaterThan(Duration.zero));
        await _pumpUntil(tester, () => !arena.isAnimating);
        await sequence;
        expect(
          arena.debugImpactCount,
          1,
          reason: 'exactly one impact per round',
        );
        expect(arena.isAnimating, isFalse);
        expect(arena.debugEnemyAttackCount, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('stage 3 choreography', () {
    testWidgets('a ranged attack lands the impact on projectile arrival', (
      tester,
    ) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 3,
                heroClassName: 'Speaker',
                enemy: _enemy('Green Slime'),
                totalExercises: 2,
                correctAnswers: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);

      final sequence = arena.runHeroAttack(validatedCorrectAnswers: 1);
      await tester.pump();

      // The release cue of the Speaker clip is frame 4 at 360 ms. The
      // projectile is released there, but the battle impact must wait.
      await _pumpUntil(
        tester,
        () => arena.debugAttackerElapsed >= const Duration(milliseconds: 360),
      );
      expect(arena.debugProjectileReleased, isTrue);
      expect(
        arena.debugImpactCount,
        0,
        reason: 'the impact waits for the projectile to arrive',
      );
      expect(arena.debugEnemyHealth, 1.0);
      expect(find.byType(CombatProjectileClip), findsOneWidget);

      await _pumpUntil(tester, () => arena.debugImpactCount == 1);
      expect(arena.debugImpactCount, 1);
      expect(arena.debugEnemyHealth, closeTo(0.5, 0.001));

      await _pumpUntil(tester, () => !arena.isAnimating);
      await sequence;
      expect(arena.debugImpactCount, 1, reason: 'exactly one impact per round');
      expect(tester.takeException(), isNull);
    });

    testWidgets('an enemy projectile travels mirrored and lands one impact', (
      tester,
    ) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 1,
                heroClassName: 'Traveler',
                enemy: _enemy('Little Imp'),
                totalExercises: 2,
                correctAnswers: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);

      final sequence = arena.runEnemyAttack();
      await tester.pump();

      await _pumpUntil(tester, () => arena.debugProjectileReleased);
      final projectile = tester.widget<CombatProjectileClip>(
        find.byType(CombatProjectileClip),
      );
      expect(
        projectile.flipX,
        isTrue,
        reason: 'the supplied projectile artwork points to the right',
      );
      expect(arena.debugImpactCount, 0);

      await _pumpUntil(tester, () => arena.debugImpactCount == 1);
      expect(arena.debugImpactCount, 1);
      expect(
        arena.debugEnemyHealth,
        1.0,
        reason: 'an incorrect answer never drains enemy health',
      );

      await _pumpUntil(tester, () => !arena.isAnimating);
      await sequence;
      expect(arena.debugImpactCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a heavy enemy attack spawns the shockwave effect', (
      tester,
    ) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 1,
                heroClassName: 'Traveler',
                enemy: _enemy('Cyclops'),
                totalExercises: 2,
                correctAnswers: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);
      expect(arena.debugEnemyStyle, 'cyclops_slam');

      final sequence = arena.runEnemyAttack();
      await tester.pump();
      await _pumpUntil(tester, () => arena.debugImpactCount == 1);

      expect(
        find.byKey(const ValueKey('combat-effect-shockwave')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('combat-impact-burst')), findsOneWidget);

      await _pumpUntil(tester, () => !arena.isAnimating);
      await sequence;
      expect(arena.debugImpactCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a melee enemy attack lands exactly one impact', (
      tester,
    ) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 5,
                heroClassName: 'Guardian',
                enemy: _enemy('Bone Skeleton'),
                totalExercises: 2,
                correctAnswers: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);

      final sequence = arena.runEnemyAttack();
      await tester.pump();
      await _pumpUntil(tester, () => arena.debugImpactCount == 1);
      expect(arena.debugImpactCount, 1);
      await _pumpUntil(tester, () => !arena.isAnimating);
      await sequence;
      expect(
        arena.debugImpactCount,
        1,
        reason: 'a dropped frame must never duplicate the impact',
      );
      expect(arena.debugEnemyHealth, 1.0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a battle without decoded clips falls back to the artwork', (
      tester,
    ) async {
      // Skip the sheet preload so the arena has to use the static artwork
      // fallback. The shared asset cache stays untouched, so no unfinished
      // decode can leak into the next test.
      await _warmCombatSheets(tester);
      LessonBattleArena.debugForceStaticFallback = true;
      addTearDown(() {
        LessonBattleArena.debugForceStaticFallback = false;
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 3,
                heroClassName: 'Speaker',
                enemy: _enemy('Green Slime'),
                totalExercises: 2,
                correctAnswers: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);

      final sequence = arena.runHeroAttack(validatedCorrectAnswers: 1);
      await tester.pump();
      await _pumpUntil(tester, () => arena.debugImpactCount == 1);
      expect(arena.debugImpactCount, 1);
      expect(
        arena.debugUsesSpriteSheets,
        isFalse,
        reason: 'the static artwork takes over when a clip cannot be decoded',
      );
      expect(arena.debugEnemyHealth, closeTo(0.5, 0.001));

      await _pumpUntil(tester, () => !arena.isAnimating);
      await sequence;
      expect(arena.debugImpactCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an unknown enemy still resolves to the static artwork', (
      tester,
    ) async {
      await _warmCombatSheets(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 360,
              child: LessonBattleArena(
                heroIndex: 0,
                heroLevel: 1,
                heroClassName: 'Traveler',
                enemy: const LessonEnemy(
                  id: 'unknown_enemy',
                  name: 'Unknown Thing',
                  asset: 'assets/enemies/Enemy Green Slime.png',
                ),
                totalExercises: 2,
                correctAnswers: 0,
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      final arena = _arena(tester);
      expect(arena.debugEnemyStyle, 'none');

      final sequence = arena.runEnemyAttack();
      await tester.pump();
      await _pumpUntil(tester, () => arena.debugImpactCount == 1);
      expect(arena.debugImpactCount, 1);
      await _pumpUntil(tester, () => !arena.isAnimating);
      await sequence;
      expect(arena.debugImpactCount, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('runner combat synchronization', () {
    testWidgets('correct answer triggers one hero attack and drains HP', (
      tester,
    ) async {
      final api = _BattleApi();
      await _pumpRunner(tester, api: api, heroClassName: 'Speaker');
      await _answer(tester, correct: true);

      final arena = _arena(tester);
      expect(arena.debugHeroAttackCount, 1);
      expect(arena.debugEnemyAttackCount, 0);
      expect(arena.debugHeroStyle, 'speaker_orb');
      // The Speaker is a ranged archetype: the impact only lands when the
      // magic orb reaches the defender.
      await _pumpUntil(tester, () => arena.debugImpactCount == 1);
      expect(arena.debugImpactCount, 1);
      // Let the HP drain animation settle so we assert rendered fill, not just prop.
      await tester.pump(const Duration(milliseconds: 300));
      final fill = tester.widget<FractionallySizedBox>(
        find.byKey(const ValueKey('enemy-hp-bar-fill')),
      );
      expect(fill.widthFactor, 0.0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('incorrect answer triggers only the enemy counter', (
      tester,
    ) async {
      final api = _BattleApi(correct: false);
      await _pumpRunner(tester, api: api);
      await _answer(tester, correct: false);

      final arena = _arena(tester);
      expect(arena.debugHeroAttackCount, 0);
      expect(arena.debugEnemyAttackCount, 1);
      await tester.pump(const Duration(milliseconds: 800));
      expect(tester.takeException(), isNull);
    });

    testWidgets('network failures never trigger a successful attack', (
      tester,
    ) async {
      final api = _BattleApi()..failAnswer = true;
      await _pumpRunner(tester, api: api);
      await _answer(tester, correct: false);

      final arena = _arena(tester);
      expect(arena.debugHeroAttackCount, 0);
      expect(arena.debugEnemyAttackCount, 0);
      expect(arena.debugImpactCount, 0);
      expect(find.text('Unable to check your answer.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rapid repeated Check taps never duplicate combat', (
      tester,
    ) async {
      final api = _BattleApi();
      await _pumpRunner(tester, api: api);
      await tester.tap(find.text('Hello'));
      await tester.pump();
      await tester.tap(find.text('Check'));
      await tester.tap(find.text('Check'), warnIfMissed: false);
      await tester.tap(find.text('Check'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 100));

      expect(_arena(tester).debugHeroAttackCount, 1);
      await tester.pump(const Duration(milliseconds: 800));
      expect(_arena(tester).debugHeroAttackCount, 1);
    });

    testWidgets('matching uses pair outcomes without duplicate finish attack', (
      tester,
    ) async {
      final api = _BattleApi()
        ..matchResponses.addAll([
          {
            'pair_correct': true,
            'correct': false,
            'is_final': false,
            'matched_pairs': {'d1': 'e1'},
            'mistake_count': 0,
          },
          {
            'pair_correct': false,
            'correct': false,
            'is_final': false,
            'matched_pairs': <String, String>{},
            'mistake_count': 1,
          },
          {
            'pair_correct': true,
            'correct': false,
            'is_final': true,
            'matched_pairs': {'d1': 'e1', 'd2': 'e2'},
            'mistake_count': 1,
          },
        ]);
      await _pumpRunner(tester, api: api, exercises: const [_match]);
      final arena = _arena(tester);

      // Correct pair -> hero attack.
      await tester.tap(find.text('Hello'));
      await tester.pump();
      await tester.tap(find.text('नमस्ते'));
      await _pumpUntil(tester, () => arena.debugHeroAttackCount == 1);
      expect(arena.debugHeroAttackCount, 1);

      // Wrong pair -> enemy counterattack. Outcomes are serialized, so the
      // counter starts after the first attack has fully recovered.
      await tester.tap(find.text('Yes'));
      await tester.pump();
      await tester.tap(find.text('हो'));
      await _pumpUntil(tester, () => arena.debugEnemyAttackCount == 1);
      expect(arena.debugEnemyAttackCount, 1);

      // Final accepted pair is itself an outcome; finishing the feedback
      // must not add a further attack on top of the pair outcomes.
      await tester.tap(find.text('Yes'));
      await tester.pump();
      await tester.tap(find.text('हो'));
      await _pumpUntil(tester, () => arena.debugHeroAttackCount == 2);
      expect(arena.debugHeroAttackCount, 2);
      expect(arena.debugEnemyAttackCount, 1);

      // The new matching layout uses a single "Attack!" action. It stays
      // disabled while the queued combat beat is still playing and unlocks
      // once the battle finished, so the lesson can never advance in the
      // middle of an animation.
      GlossaButton attackButton() => tester.widget<GlossaButton>(
        find.widgetWithText(GlossaButton, 'Attack!'),
      );
      expect(arena.isAnimating, isTrue);
      expect(
        attackButton().onPressed,
        isNull,
        reason: 'the forward action waits for the combat beat',
      );
      for (
        var index = 0;
        index < 40 && attackButton().onPressed == null;
        index++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        attackButton().onPressed,
        isNotNull,
        reason: 'the forward action unlocks after the combat beat',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('successful completion plays enemy defeat before results', (
      tester,
    ) async {
      final api = _BattleApi();
      await _pumpRunner(tester, api: api);
      await _answer(tester, correct: true);
      await _pumpUntil(
        tester,
        () => find.text('Continue').evaluate().isNotEmpty,
      );
      expect(find.text('Continue'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_arena(tester).debugLastAction, 'enemyDefeat');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      // Stage 4 inserts the finite victory celebration between the defeat
      // beat and the compact results route.
      await _pumpUntil(tester, () => find.text('Victory!').evaluate().isNotEmpty);
      await _pumpUntil(
        tester,
        () => find.text('Level up reached').evaluate().isNotEmpty,
      );
      expect(find.text('Level up reached'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('failed checkpoint plays hero defeat before results', (
      tester,
    ) async {
      final api = _BattleApi(passed: false);
      await _pumpRunner(tester, api: api);
      await _answer(tester, correct: true);
      await _pumpUntil(
        tester,
        () => find.text('Continue').evaluate().isNotEmpty,
      );
      expect(find.text('Continue'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(_arena(tester).debugLastAction, 'heroDefeat');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(find.text('Level up reached'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
