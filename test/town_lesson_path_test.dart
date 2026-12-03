import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/features/town/screens/town_screen.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/models/demo_user.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';
import 'package:glossa_app/shared/repositories/backend_api.dart';

import 'support/mock_data.dart';

class _TownPathApi extends BackendApi {
  @override
  Future<String?> get token async => null;

  @override
  Future<void> logout() async {}

  @override
  Future<DemoUser> login({
    required String email,
    required String password,
  }) async => seedUser.copyWith(activeCourseId: 'en_new');

  @override
  Future<List<Lesson>> lessons({String? courseId}) async => mockLessons;

  @override
  Future<Map<String, dynamic>> startLessonRun(String lessonId) async => {
    'run_id': 'town-path-run',
    'answered_exercise_ids': <String>[],
    'original_results': <String, bool>{},
    'review_queue': <String>[],
    'corrected_exercise_ids': <String>[],
    'matched_pairs_by_exercise': <String, dynamic>{},
    'needs_completion': false,
  };

  @override
  Future<Map<String, dynamic>> reviewQueue(
    String lessonId,
    String runId,
  ) async => {'review_queue': <String>[], 'corrected_exercise_ids': <String>[]};

  @override
  Future<List<Exercise>> exercises(String lessonId) async => const [
    Exercise(
      id: 'town-path-exercise',
      type: ExerciseType.fillBlank,
      instruction: 'Choose the answer',
      options: [AnswerOption(id: 'answer', text: 'answer')],
    ),
  ];
}

const _pathLessons = [
  Lesson(
    id: 'lesson_1',
    unitId: 1,
    sequence: 1,
    unitTitle: 'Greetings',
    title: 'Rice and Bread',
    subtitle: 'Match words',
    exerciseType: ExerciseType.matchWords,
    status: LessonStatus.completed,
    xpReward: 20,
    plannedExerciseCount: 5,
  ),
  Lesson(
    id: 'lesson_2',
    unitId: 1,
    sequence: 2,
    unitTitle: 'Greetings',
    title: 'Around the House',
    subtitle: 'Fill in the blank',
    exerciseType: ExerciseType.fillBlank,
    status: LessonStatus.available,
    xpReward: 20,
    plannedExerciseCount: 6,
  ),
  Lesson(
    id: 'lesson_3',
    unitId: 1,
    sequence: 3,
    unitTitle: 'Greetings',
    title: 'Fruits and Veggies',
    subtitle: 'Picture to word',
    exerciseType: ExerciseType.pictureToWord,
    status: LessonStatus.locked,
    xpReward: 20,
    requiredLevel: 3,
    plannedExerciseCount: 5,
  ),
];

Future<ProviderContainer> _pumpTown(
  WidgetTester tester, {
  List<Lesson> lessons = _pathLessons,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final api = _TownPathApi();
  final container = ProviderContainer(
    overrides: [
      backendApiProvider.overrideWithValue(api),
      townMapProvider.overrideWith((ref) async => lessons),
    ],
  );
  addTearDown(container.dispose);
  container.read(gameStateProvider.notifier).state = GameState(
    user: seedUser.copyWith(activeCourseId: 'en_new'),
    isAuthenticated: true,
    lessons: lessons,
  );

  final router = GoRouter(
    initialLocation: AppRoutes.town,
    routes: [
      GoRoute(
        path: AppRoutes.town,
        builder: (context, state) => const TownScreen(),
      ),
      GoRoute(
        path: AppRoutes.battleLoading,
        builder: (context, state) => const Scaffold(body: Text('Battle flow')),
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
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return container;
}

void main() {
  group('Town lesson path', () {
    testWidgets('lesson details stay hidden until a node is tapped', (
      tester,
    ) async {
      await _pumpTown(tester);

      expect(find.text('Rice and Bread'), findsNothing);
      expect(find.text('Around the House'), findsNothing);
      expect(find.text('START'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lesson-node-lesson_2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('Around the House'), findsOneWidget);
      expect(find.text('Begin battle'), findsOneWidget);
      expect(find.byKey(const Key('lesson-info-card')), findsOneWidget);
      expect(find.text('6 exercises · 20 XP'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lesson-node-lesson_1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.text('Around the House'), findsNothing);
      expect(find.text('Rice and Bread'), findsOneWidget);
      expect(find.byKey(const Key('lesson-info-card')), findsOneWidget);

      await tester.tap(find.byKey(const Key('lesson-node-lesson_1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.byKey(const Key('lesson-info-card')), findsNothing);
    });

    testWidgets('available lesson begins the battle from its card', (
      tester,
    ) async {
      final container = await _pumpTown(tester);

      await tester.tap(find.byKey(const Key('lesson-node-lesson_2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      await tester.tap(find.text('Begin battle'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Battle flow'), findsOneWidget);
      expect(container.read(gameStateProvider).activeLessonId, 'lesson_2');
    });

    testWidgets('completed lesson replays from its card', (tester) async {
      final container = await _pumpTown(tester);

      await tester.tap(find.byKey(const Key('lesson-node-lesson_1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.text('Replay'), findsOneWidget);
      expect(find.text('Begin battle'), findsNothing);

      await tester.tap(find.text('Replay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Battle flow'), findsOneWidget);
      expect(container.read(gameStateProvider).activeLessonId, 'lesson_1');
    });

    testWidgets('locked lesson explains why it cannot be started', (
      tester,
    ) async {
      final container = await _pumpTown(tester);

      await tester.tap(find.byKey(const Key('lesson-node-lesson_3')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(
        find.text('Clear the previous lesson to unlock this one.'),
        findsOneWidget,
      );
      expect(find.text('Begin battle'), findsNothing);
      expect(find.text('Replay'), findsNothing);
      expect(container.read(gameStateProvider).activeLessonId, isNull);
    });

    testWidgets('tapping outside the card dismisses it', (tester) async {
      await _pumpTown(tester);

      await tester.tap(find.byKey(const Key('lesson-node-lesson_2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byKey(const Key('lesson-info-card')), findsOneWidget);

      await tester.tap(find.text('Ready, LeBron?'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.byKey(const Key('lesson-info-card')), findsNothing);
    });

    testWidgets('checkpoint and final boss use distinct icons', (tester) async {
      await _pumpTown(
        tester,
        lessons: const [
          Lesson(
            id: 'L03',
            unitId: 1,
            sequence: 1,
            unitTitle: 'Greetings',
            title: 'Checkpoint',
            subtitle: 'Boss',
            exerciseType: ExerciseType.matchWords,
            status: LessonStatus.available,
            isCheckpoint: true,
            plannedExerciseCount: 5,
          ),
          Lesson(
            id: 'L15',
            unitId: 1,
            sequence: 2,
            unitTitle: 'Greetings',
            title: 'Final Boss',
            subtitle: 'Capstone',
            exerciseType: ExerciseType.matchWords,
            status: LessonStatus.available,
            isCapstone: true,
            plannedExerciseCount: 5,
          ),
        ],
      );

      expect(find.byIcon(Icons.shield_rounded), findsOneWidget);
      expect(find.byIcon(Icons.sports_martial_arts_rounded), findsOneWidget);
    });

    testWidgets('card stays inside a small viewport', (tester) async {
      await _pumpTown(tester, size: const Size(320, 640));

      await tester.tap(find.byKey(const Key('lesson-node-lesson_2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();

      expect(find.byKey(const Key('lesson-info-card')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
