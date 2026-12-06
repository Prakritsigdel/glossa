import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/features/lessons/screens/lesson_runner_screen.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';
import 'package:glossa_app/features/progression/screens/hero_upgrade_screen.dart';
import 'package:glossa_app/features/progression/widgets/victory_celebration.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/models/demo_user.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';
import 'package:glossa_app/shared/repositories/backend_api.dart';

class _Stage5Api extends BackendApi {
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
  };

  @override
  Future<DemoUser> me() async => DemoUser(
    id: 'u1',
    name: 'Tester',
    email: 'tester@example.com',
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

const _matchExercise = Exercise(
  id: 'L01-M01',
  type: ExerciseType.matchWords,
  instruction: 'Match the words',
  options: [
    AnswerOption(id: 'd1', text: 'नमस्ते', isDevanagari: true),
    AnswerOption(id: 'e1', text: 'Hello'),
  ],
);

const _translateExercise = Exercise(
  id: 'L01-T01',
  type: ExerciseType.translate,
  instruction: 'Translate',
  prompt: 'Hello',
  options: [],
  wordTiles: [
    AnswerOption(id: 't1', text: 'नमस्ते', isDevanagari: true),
  ],
);

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int maxSteps = 40,
}) async {
  for (var index = 0; index < maxSteps && !condition(); index++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('exercise enemy copy survives provider-scope reduction at 360x640', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final enemyName = LessonEnemy.forLesson('L01')?.name ?? 'the enemy';
    for (final exercise in [_matchExercise, _translateExercise]) {
      final container = ProviderContainer(
        overrides: [
          backendApiProvider.overrideWithValue(_Stage5Api()),
        ],
      );
      container.read(gameStateProvider.notifier).state = GameState(
        user: const DemoUser(
          id: 'u1',
          name: 'Tester',
          email: 'tester@example.com',
          activeCourseId: 'en_new',
        ),
        isAuthenticated: true,
        exercises: [exercise],
        activeLessonId: 'L01',
        runId: 'run-1',
      );
      final router = GoRouter(
        initialLocation: '/run',
        routes: [
          GoRoute(path: '/run', builder: (_, _) => const LessonRunnerScreen()),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));

      final expected = exercise.type == ExerciseType.matchWords
          ? 'Every match weakens $enemyName.'
          : 'Every answer weakens $enemyName.';
      expect(find.text(expected), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      router.dispose();
      container.dispose();
    }
  });

  testWidgets('hero evolution Continue is single-shot under rapid taps', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(gameStateProvider.notifier).state = GameState(
      user: const DemoUser(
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
    await tester.ensureVisible(find.text('Equip and continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Equip and continue'));
    await tester.tap(find.text('Equip and continue'), warnIfMissed: false);
    await tester.tap(find.text('Equip and continue'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(find.text('Town'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('victory overlay fits 360x640 with normal and reduced motion', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    for (final reduced in [false, true]) {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: const MaterialApp(
            home: VictoryCelebrationOverlay(
              heroIndex: 1,
              heroLevel: 3,
              heroClassName: 'Speaker',
              creditedXp: 12,
              milestones: ['Perfect run'],
            ),
          ),
        ),
      );
      await _pumpUntil(tester, () => find.text('Victory!').evaluate().isNotEmpty);
      expect(find.textContaining('XP credited'), findsOneWidget);
      expect(find.byType(GlossaButton), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
