import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import 'package:glossa_app/core/motion/motion_widgets.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/core/widgets/hero_avatar.dart';
import 'package:glossa_app/features/lessons/screens/lesson_runner_screen.dart';
import 'package:glossa_app/features/lessons/widgets/battle_combat.dart';
import 'package:glossa_app/features/lessons/widgets/combat_animation_registry.dart';
import 'package:glossa_app/features/lessons/widgets/victory_asset_registry.dart';
import 'package:glossa_app/features/progression/screens/hero_upgrade_screen.dart';
import 'package:glossa_app/features/progression/screens/level_up_screen.dart';
import 'package:glossa_app/features/progression/widgets/result_milestones.dart';
import 'package:glossa_app/features/progression/widgets/victory_celebration.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/models/demo_user.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';
import 'package:glossa_app/shared/repositories/backend_api.dart';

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

class _VictoryApi extends BackendApi {
  int submitCalls = 0;
  bool passed = true;
  int mistakesCorrected = 0;

  @override
  Future<String?> get token async => null;

  @override
  Future<Map<String, dynamic>> answerExercise(
    String lessonId,
    Map<String, dynamic> answer,
  ) async => {
    'correct': true,
    'is_final': true,
    'matched_pairs': <String, String>{},
    'xp_earned': 2,
    'mistake_count': 0,
    'correct_option_id': 'o1',
  };

  @override
  Future<Map<String, dynamic>> submitAttempt(
    String lessonId, {
    List<Map<String, dynamic>> answers = const [],
    String? idempotencyKey,
  }) async {
    submitCalls++;
    return {
      'passed': passed,
      'correct_answers': passed ? 1 : 0,
      'total_questions': 1,
      'credited_xp': 12,
      'earned_xp': 12,
      'xp_max': 12,
      'already_completed': false,
      'level_up': true,
      'old_level': 2,
      'new_level': 3,
      'stat_gains': <String, int>{'hp': 2},
      'hero_stats': <String, int>{'hp': 102},
      'new_vocabulary': [
        {'newari': 'नमस्ते'},
      ],
      'mistakes_corrected': mistakesCorrected,
      'results': <Map<String, dynamic>>[],
    };
  }

  @override
  Future<DemoUser> me() async => DemoUser(
    id: 'u1',
    name: 'Tester',
    email: 'tester@example.com',
    heroIndex: 1,
    heroClassName: 'Speaker',
    level: 3,
  );

  @override
  Future<List<Lesson>> lessons({String? courseId}) async => const [];

  @override
  Future<List<Map<String, dynamic>>> townMap(String courseId) async => const [];

  @override
  Future<Map<String, dynamic>> reviewQueue(
    String lessonId,
    String runId,
  ) async => {'review_queue': <String>[], 'corrected_exercise_ids': <String>[]};
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxSteps = 80,
  Duration step = const Duration(milliseconds: 50),
}) async {
  for (var index = 0; index < maxSteps && !condition(); index++) {
    await tester.pump(step);
  }
}

void main() {
  group('hero victory registry', () {
    test('maps all eight approved hero identities exactly once', () {
      expect(HeroVictoryAssetRegistry.all, hasLength(8));
      expect(
        HeroVictoryAssetRegistry.all.map((asset) => asset.assetPath).toSet(),
        hasLength(8),
      );
      expect(
        HeroVictoryAssetRegistry.all.map((asset) => asset.identity).toSet(),
        hasLength(8),
      );

      for (final asset in HeroVictoryAssetRegistry.all) {
        expect(File(asset.assetPath).existsSync(), isTrue, reason: asset.assetPath);
      }

      final expected = <String, String>{
        'Traveler-boy': 'assets/hero_animations/Pixel_Art_RPG_Character_Animations_v2.json',
        'Traveler-girl': 'assets/hero_animations/Fantasy_Traveler_Victory_Pose_v2.json',
        'Speaker-boy': 'assets/hero_animations/male fantasy RPG Speaker.json',
        'Speaker-girl': 'assets/hero_animations/Fantasy_Speaker_Victory_Animation_v1.json',
        'Guardian-boy': 'assets/hero_animations/Guardian_Victory_Spear_Toss_v1.json',
        'Guardian-girl': 'assets/hero_animations/Guardian_Victory_Pixel_Art_v1.json',
        'Sage-boy': 'assets/hero_animations/Sage_Victory_Jump_Staff_Burst_v1.json',
        'Sage-girl': 'assets/hero_animations/Fantasy_Sage_Victory_Animation_v1.json',
      };
      for (final asset in HeroVictoryAssetRegistry.all) {
        expect(asset.assetPath, expected[asset.identity]);
      }
      expect(
        HeroVictoryAssetRegistry.all
            .where((asset) => asset.usesStaticHeroFallback)
            .map((asset) => asset.identity),
        ['Speaker-girl'],
      );
    });

    test('resolves backend classes, genders and evolution fallback', () {
      expect(
        HeroVictoryAssetRegistry.resolve(heroClassName: 'Traveler', heroIndex: 0)
            .identity,
        'Traveler-boy',
      );
      expect(
        HeroVictoryAssetRegistry.resolve(heroClassName: 'Speaker', heroIndex: 1)
            .identity,
        'Speaker-girl',
      );
      expect(
        HeroVictoryAssetRegistry.resolve(heroClassName: 'Guardian', heroIndex: 0)
            .identity,
        'Guardian-boy',
      );
      // The backend curve calls the same evolution family Master; the art
      // calls it Sage.
      expect(
        HeroVictoryAssetRegistry.resolve(heroClassName: 'Master', heroIndex: 1)
            .identity,
        'Sage-girl',
      );
      expect(
        HeroVictoryAssetRegistry.resolve(heroClassName: null, heroIndex: 0, heroLevel: 5)
            .identity,
        'Guardian-boy',
      );
      expect(
        HeroVictoryAssetRegistry.resolve(heroClassName: 'Unknown', heroIndex: 1, heroLevel: 7)
            .identity,
        'Sage-girl',
      );
    });

    // ignore: deprecated_member_use_from_same_package
    test('legacy victory resolver delegates to the production registry', () {
      // ignore: deprecated_member_use_from_same_package
      final legacy = heroVictoryAsset(heroClassName: 'Guardian', heroIndex: 1);
      expect(
        legacy,
        HeroVictoryAssetRegistry.resolve(
          heroClassName: 'Guardian',
          heroIndex: 1,
        ).assetPath,
      );
    });

    test('combat registry accepts the backend Master class', () {
      final hero = CombatAnimationRegistry.heroFor(
        heroIndex: 0,
        heroClassName: 'Master',
        heroLevel: 8,
      );
      expect(hero.id, CombatCharacterIds.maleSage);
    });
  });

  group('supported result milestones', () {
    test('derives only committed contract facts', () {
      final gs = GameState(
        user: const DemoUser(id: 'u1', name: 'Tester', email: 't@example.com', streak: 3),
        lastPassed: true,
        lastLevelUp: true,
        lastCorrectAnswers: 5,
        lastTotalQuestions: 5,
        lastStatGains: const {'hp': 2},
        lastNewVocabulary: const [
          {'newari': 'नमस्ते'},
        ],
        lastMistakesCorrected: 0,
      );
      final milestones = lessonMilestones(gs, isCheckpoint: true);
      expect(milestones, containsAll(<String>['Perfect run', 'Level up']));
      expect(milestones, contains('Stats up'));
      expect(milestones, contains('New words: 1'));
      expect(milestones, contains('Checkpoint cleared'));
      expect(milestones, contains('Streak day 3'));
    });

    test('corrected mistakes are not classified as a perfect run', () {
      final gs = GameState(
        user: const DemoUser(id: 'u1', name: 'Tester', email: 't@example.com'),
        lastCorrectAnswers: 5,
        lastTotalQuestions: 5,
        lastMistakesCorrected: 1,
      );
      final milestones = lessonMilestones(gs, isCheckpoint: false);
      expect(milestones, isNot(contains('Perfect run')));
      expect(milestones, contains('Mistakes fixed: 1'));
      expect(milestones, isNot(contains('Checkpoint cleared')));
      expect(milestones, isNot(contains('Streak day 1')));
    });

    test('does not invent milestones for an empty result', () {
      final gs = GameState(
        user: const DemoUser(id: 'u1', name: 'Tester', email: 't@example.com'),
      );
      expect(lessonMilestones(gs, isCheckpoint: false), isEmpty);
    });
  });

  group('victory overlay lifecycle', () {
    testWidgets('known blank composition uses static fallback and finishes once', (
      tester,
    ) async {
      var finishedCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: VictoryCelebrationOverlay(
            heroIndex: 1,
            heroLevel: 3,
            heroClassName: 'Speaker',
            creditedXp: 12,
            milestones: const ['Perfect run'],
            onFinished: () => finishedCount++,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byType(HeroAvatar), findsOneWidget);
      expect(find.textContaining('XP credited'), findsOneWidget);
      expect(find.text('Perfect run'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(finishedCount, 1);
      await tester.pump(const Duration(milliseconds: 200));
      expect(finishedCount, 1);
    });

    testWidgets('disposal cleans up timers and controllers without duplicate callbacks', (
      tester,
    ) async {
      var finishedCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: VictoryCelebrationOverlay(
            heroIndex: 1,
            heroLevel: 3,
            heroClassName: 'Speaker',
            creditedXp: 12,
            onFinished: () => finishedCount++,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Dispose before the finite timeline or safety timer can finish.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      expect(finishedCount, 0);
      expect(tester.takeException(), isNull);

      // A complete run signals exactly once and stays single-shot after dispose.
      finishedCount = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: VictoryCelebrationOverlay(
            heroIndex: 1,
            heroLevel: 3,
            heroClassName: 'Speaker',
            creditedXp: 12,
            onFinished: () => finishedCount++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(finishedCount, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
      expect(finishedCount, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion avoids Lottie and finishes once', (tester) async {
      var finishedCount = 0;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: VictoryCelebrationOverlay(
              heroIndex: 0,
              heroLevel: 1,
              heroClassName: 'Traveler',
              creditedXp: 7,
              onFinished: () => finishedCount++,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byType(HeroAvatar), findsOneWidget);
      expect(find.textContaining('XP credited'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(finishedCount, 1);
      await tester.pump(const Duration(milliseconds: 200));
      expect(finishedCount, 1);
    });
  });

  group('lesson completion transition', () {
    testWidgets(
      'success plays one credited victory beat then navigates once',
      (tester) async {
        final api = _VictoryApi();
        final container = ProviderContainer(
          overrides: [backendApiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);
        container.read(gameStateProvider.notifier).state = GameState(
          user: DemoUser(
            id: 'u1',
            name: 'Tester',
            email: 'tester@example.com',
            heroIndex: 1,
            heroClassName: 'Speaker',
            level: 2,
            activeCourseId: 'en_new',
          ),
          isAuthenticated: true,
          exercises: const [_fillBlank],
          activeLessonId: 'L01',
          runId: 'run-1',
        );
        final router = GoRouter(
          initialLocation: '/run',
          routes: [
            GoRoute(path: '/run', builder: (_, _) => const LessonRunnerScreen()),
            GoRoute(
              path: '/level-up',
              builder: (_, _) => const LevelUpScreen(),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pump(const Duration(milliseconds: 700));

        await tester.tap(find.text('Hello'));
        await tester.pump();
        await tester.tap(find.text('Check'));
        await tester.pump(const Duration(milliseconds: 100));
        await _pumpUntil(tester, () => find.text('Continue').evaluate().isNotEmpty);
        // Wait for the combat beat to release the forward action.
        await _pumpUntil(
          tester,
          () => tester
              .widget<GlossaButton>(
                find.widgetWithText(GlossaButton, 'Continue'),
              )
              .onPressed !=
          null,
        );
        // Rapid repeated taps must still produce exactly one backend
        // completion and one results navigation.
        await tester.tap(find.text('Continue'));
        await tester.tap(find.text('Continue'), warnIfMissed: false);
        await tester.tap(find.text('Continue'), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 900));

        expect(api.submitCalls, 1);
        await _pumpUntil(tester, () => find.text('Victory!').evaluate().isNotEmpty);
        expect(find.textContaining('XP credited'), findsOneWidget);
        // The static female-Speaker fallback must use the identity captured
        // before the backend refreshed the profile to the evolved level 3.
        expect(tester.widget<HeroAvatar>(find.byType(HeroAvatar)).level, 2);
        await _pumpUntil(
          tester,
          () => find.text('Lesson complete!').evaluate().isNotEmpty,
        );
        expect(find.text('Victory!'), findsNothing);
        expect(api.submitCalls, 1);
      },
    );

    testWidgets('completion after mistake review submits exactly once', (
      tester,
    ) async {
      final api = _VictoryApi();
      final container = ProviderContainer(
        overrides: [backendApiProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      container.read(gameStateProvider.notifier).state = GameState(
        user: DemoUser(
          id: 'u1',
          name: 'Tester',
          email: 'tester@example.com',
          heroIndex: 1,
          heroClassName: 'Speaker',
          level: 2,
          activeCourseId: 'en_new',
        ),
        isAuthenticated: true,
        exercises: const [_fillBlank],
        activeLessonId: 'L01',
        runId: 'run-1',
        isReviewingMistakes: true,
        reviewQueue: const ['L01-E01'],
        reviewTotalCount: 1,
      );
      final router = GoRouter(
        initialLocation: '/run',
        routes: [
          GoRoute(path: '/run', builder: (_, _) => const LessonRunnerScreen()),
          GoRoute(
            path: '/level-up',
            builder: (_, _) => const LevelUpScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.text('Hello'));
      await tester.pump();
      await tester.tap(find.text('Check'));
      await tester.pump(const Duration(milliseconds: 100));
      await _pumpUntil(tester, () => find.text('Continue').evaluate().isNotEmpty);
      await _pumpUntil(
        tester,
        () => tester
            .widget<GlossaButton>(find.widgetWithText(GlossaButton, 'Continue'))
            .onPressed !=
        null,
      );
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 900));
      expect(api.submitCalls, 1);
      await _pumpUntil(tester, () => find.text('Victory!').evaluate().isNotEmpty);
      await _pumpUntil(
        tester,
        () => find.text('Lesson complete!').evaluate().isNotEmpty,
      );
      expect(api.submitCalls, 1);
    });

    testWidgets('failed checkpoint never shows a victory celebration', (
      tester,
    ) async {
      final api = _VictoryApi()..passed = false;
      final checkpoint = Lesson(
        id: 'L01',
        title: 'Checkpoint',
        subtitle: 'Checkpoint',
        exerciseType: ExerciseType.fillBlank,
        status: LessonStatus.available,
        isCheckpoint: true,
      );
      final container = ProviderContainer(
        overrides: [
          backendApiProvider.overrideWithValue(api),
          townMapProvider.overrideWith((ref) async => [checkpoint]),
        ],
      );
      addTearDown(container.dispose);
      container.read(gameStateProvider.notifier).state = GameState(
        user: DemoUser(
          id: 'u1',
          name: 'Tester',
          email: 'tester@example.com',
          heroIndex: 1,
          heroClassName: 'Speaker',
          level: 2,
          activeCourseId: 'en_new',
        ),
        isAuthenticated: true,
        lessons: const [],
        exercises: const [_fillBlank],
        activeLessonId: 'L01',
        runId: 'run-1',
      );
      final router = GoRouter(
        initialLocation: '/run',
        routes: [
          GoRoute(path: '/run', builder: (_, _) => const LessonRunnerScreen()),
          GoRoute(
            path: '/level-up',
            builder: (_, _) => const LevelUpScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.text('Hello'));
      await tester.pump();
      await tester.tap(find.text('Check'));
      await tester.pump(const Duration(milliseconds: 100));
      await _pumpUntil(tester, () => find.text('Continue').evaluate().isNotEmpty);
      await _pumpUntil(
        tester,
        () => tester
            .widget<GlossaButton>(find.widgetWithText(GlossaButton, 'Continue'))
            .onPressed !=
        null,
      );
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.state<LessonBattleArenaState>(find.byType(LessonBattleArena))
            .debugLastAction,
        'heroDefeat',
      );
      await _pumpUntil(
        tester,
        () => find.text('Try again!').evaluate().isNotEmpty,
      );
      expect(find.byType(VictoryCelebrationOverlay), findsNothing);
      expect(find.text('Victory!'), findsNothing);
      expect(api.submitCalls, 1);
    });
  });

  group('compact results and evolution', () {
    testWidgets('passed level-up results celebrate committed facts', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(gameStateProvider.notifier).state = GameState(
        user: DemoUser(
          id: 'u1',
          name: 'Tester',
          email: 'tester@example.com',
          heroIndex: 1,
          heroClassName: 'Speaker',
          level: 3,
          xpInLevel: 40,
          xpToNextLevel: 150,
          streak: 3,
        ),
        activeLessonId: 'L01',
        lastPassed: true,
        lastLevelUp: true,
        lastOldLevel: 2,
        lastNewLevel: 3,
        lastCorrectAnswers: 5,
        lastTotalQuestions: 5,
        lastEarnedXp: 12,
        lastXpMax: 12,
        lastStatGains: const {'hp': 2},
        lastNewVocabulary: const [
          {'newari': 'नमस्ते'},
        ],
      );
      final router = GoRouter(
        initialLocation: '/level-up',
        routes: [
          GoRoute(
            path: '/level-up',
            builder: (_, _) => const LevelUpScreen(),
          ),
          GoRoute(path: '/town-loading', builder: (_, _) => const Scaffold(body: Text('Town'))),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('LEVEL UP! You reached level 3'), findsOneWidget);
      expect(find.text('+12'), findsOneWidget);
      expect(
        find.byType(LottieBuilder),
        findsNothing,
        reason: 'female Speaker uses the static results fallback',
      );
      expect(find.byType(HeroAvatar), findsWidgets);
      expect(find.text('Perfect run'), findsOneWidget);
      expect(find.text('Stats up'), findsOneWidget);
      expect(find.text('New words: 1'), findsOneWidget);
      expect(find.text('Streak day 3'), findsOneWidget);
    });

    testWidgets('hero evolution gets a finite celebration and routes to town', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(gameStateProvider.notifier).state = GameState(
        user: DemoUser(
          id: 'u1',
          name: 'Tester',
          email: 'tester@example.com',
          heroIndex: 0,
          heroClassName: 'Guardian',
          level: 5,
        ),
        lastPassed: true,
        lastLevelUp: true,
        lastOldLevel: 4,
        lastNewLevel: 5,
      );
      final router = GoRouter(
        initialLocation: '/hero-upgrade',
        routes: [
          GoRoute(
            path: '/hero-upgrade',
            builder: (_, _) => const HeroUpgradeScreen(),
          ),
          GoRoute(
            path: '/town-loading',
            builder: (_, _) => const Scaffold(body: Text('Town')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Level 5 reached'), findsOneWidget);
      expect(find.byType(CelebrationParticles), findsOneWidget);
      await tester.ensureVisible(find.text('Equip and continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Equip and continue'));
      await tester.pumpAndSettle();
      expect(find.text('Town'), findsOneWidget);
    });

    testWidgets('results remain stable at narrow and reduced-motion layouts', (
      tester,
    ) async {
      for (final reduced in [false, true]) {
        for (final size in const [Size(320, 568), Size(360, 900)]) {
          await tester.binding.setSurfaceSize(size);
          final container = ProviderContainer();
          container.read(gameStateProvider.notifier).state = GameState(
            user: DemoUser(
              id: 'u1',
              name: 'Tester',
              email: 'tester@example.com',
              heroIndex: 1,
              heroClassName: 'Speaker',
              level: 3,
            ),
            lastPassed: true,
            lastLevelUp: true,
            lastCorrectAnswers: 4,
            lastTotalQuestions: 5,
            lastEarnedXp: 12,
            lastXpMax: 12,
            lastStatGains: const {'hp': 2, 'attack': 1},
          );
          final router = GoRouter(
            initialLocation: '/level-up',
            routes: [
              GoRoute(
                path: '/level-up',
                builder: (_, _) => const LevelUpScreen(),
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: MaterialApp.router(routerConfig: router),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Lesson complete!'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
        }
      }
      await tester.binding.setSurfaceSize(null);
    });
  });
}
