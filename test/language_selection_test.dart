import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/core/widgets/glossa_card.dart';
import 'package:glossa_app/features/character/screens/character_selection_screen.dart';
import 'package:glossa_app/features/onboarding/screens/language_selection_screen.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/models/demo_user.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';
import 'package:glossa_app/shared/repositories/backend_api.dart';

import 'support/mock_data.dart';

CourseLanguage _language(String id, String english, String native) =>
    CourseLanguage(
      id: id,
      nameEnglish: english,
      nameNative: native,
      script: 'Devanagari',
    );

final _newariCourse = Course(
  id: SupportedCourses.englishToNewari,
  name: 'English → Newari',
  description: 'Learn Newari starting from English',
  sourceLanguage: _language('en', 'English', 'English'),
  targetLanguage: _language('new', 'Newari', 'नेपाल भाषा'),
);

final _maithiliCourse = Course(
  id: 'en_mai',
  name: 'English → Maithili',
  sourceLanguage: _language('en', 'English', 'English'),
  targetLanguage: _language('mai', 'Maithili', 'मैथिली'),
);

class _LanguageApi extends BackendApi {
  _LanguageApi({this.coursesValue = const []});

  List<Course> coursesValue;
  Completer<DemoUser>? updateCompleter;
  int courseCalls = 0;
  int updateCalls = 0;
  int lessonCalls = 0;

  DemoUser enrolledUser = const DemoUser(
    id: 'onboarding-user',
    name: 'New Learner',
    email: 'new@glossa.com',
    activeCourseId: SupportedCourses.englishToNewari,
  );
  DemoUser loginUser = const DemoUser(
    id: 'other-user',
    name: 'Other Learner',
    email: 'other@glossa.com',
    activeCourseId: SupportedCourses.englishToNewari,
  );

  @override
  Future<String?> get token async => null;

  @override
  Future<void> logout() async {}

  @override
  Future<DemoUser> login({
    required String email,
    required String password,
  }) async => loginUser;

  @override
  Future<List<Course>> courses() async {
    courseCalls++;
    return coursesValue;
  }

  @override
  Future<DemoUser> updateActiveCourse(String courseId) async {
    updateCalls++;
    if (updateCompleter != null) return updateCompleter!.future;
    return enrolledUser;
  }

  @override
  Future<DemoUser> updateProfile({String? name, int? heroIndex}) async =>
      DemoUser(
        id: 'onboarding-user',
        name: name ?? 'New Learner',
        email: 'new@glossa.com',
        heroIndex: heroIndex ?? 0,
      );

  @override
  Future<List<Lesson>> lessons({String? courseId}) async {
    lessonCalls++;
    return mockLessons;
  }
}

DemoUser _newUser({int xp = 0, int wordsFound = 0}) => DemoUser(
  id: 'onboarding-user',
  name: 'New Learner',
  email: 'new@glossa.com',
  xp: xp,
  wordsFound: wordsFound,
  heroStats: const {
    'hp': 100,
    'attack': 10,
    'defense': 8,
    'speed': 8,
    'magic': 10,
  },
);

void main() {
  group('Language selection onboarding', () {
    testWidgets(
      'shows only the available Newari course with default selection',
      (tester) async {
        final api = _LanguageApi(
          coursesValue: [_newariCourse, _maithiliCourse],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [backendApiProvider.overrideWithValue(api)],
            child: const MaterialApp(home: LanguageSelectionScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Choose your language'), findsOneWidget);
        expect(
          find.text(
            'English-to-Newari is the currently available course. More languages are planned for future updates.',
          ),
          findsOneWidget,
        );
        expect(find.text('नेपाल भाषा'), findsOneWidget);
        expect(find.text('Newari'), findsOneWidget);
        expect(find.text('English → Newari'), findsOneWidget);
        expect(find.text('Starter language'), findsOneWidget);
        expect(find.text('न'), findsOneWidget);
        expect(
          find.text('More languages coming in the future'),
          findsOneWidget,
        );
        expect(
          find.text('Your hero begins the journey in the language of home.'),
          findsOneWidget,
        );
        expect(find.text('Begin quest'), findsOneWidget);
        expect(find.text('मैथिली'), findsNothing);
        expect(find.text('Maithili'), findsNothing);

        final cards = tester
            .widgetList<GlossaCard>(find.byType(GlossaCard))
            .toList();
        expect(cards, hasLength(1));
        expect(cards.single.isSelected, isTrue);
        expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      },
    );

    testWidgets('Begin quest enrolls once and continues to Town loading', (
      tester,
    ) async {
      final api = _LanguageApi(coursesValue: [_newariCourse]);
      final container = ProviderContainer(
        overrides: [backendApiProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      container.read(gameStateProvider.notifier).state = GameState(
        user: _newUser(),
        isAuthenticated: true,
      );

      final router = GoRouter(
        initialLocation: AppRoutes.languageSelect,
        routes: [
          GoRoute(
            path: AppRoutes.languageSelect,
            builder: (context, state) => const LanguageSelectionScreen(),
          ),
          GoRoute(
            path: AppRoutes.townLoading,
            builder: (context, state) =>
                const Scaffold(body: Text('Town loading reached')),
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

      await tester.tap(find.text('Begin quest'));
      await tester.pumpAndSettle();

      expect(api.updateCalls, 1);
      expect(api.lessonCalls, 1);
      expect(find.text('Town loading reached'), findsOneWidget);
      expect(
        container.read(gameStateProvider).user.activeCourseId,
        SupportedCourses.englishToNewari,
      );
      expect(container.read(gameStateProvider).lessons, isNotEmpty);
    });

    testWidgets('rapid Begin quest taps submit the course only once', (
      tester,
    ) async {
      final api = _LanguageApi(coursesValue: [_newariCourse]);
      final completer = Completer<DemoUser>();
      api.updateCompleter = completer;

      final container = ProviderContainer(
        overrides: [backendApiProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      container.read(gameStateProvider.notifier).state = GameState(
        user: _newUser(),
        isAuthenticated: true,
      );

      final router = GoRouter(
        initialLocation: AppRoutes.languageSelect,
        routes: [
          GoRoute(
            path: AppRoutes.languageSelect,
            builder: (context, state) => const LanguageSelectionScreen(),
          ),
          GoRoute(
            path: AppRoutes.townLoading,
            builder: (context, state) =>
                const Scaffold(body: Text('Town loading reached')),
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

      await tester.tap(find.byType(GlossaButton));
      await tester.pump();
      await tester.tap(find.byType(GlossaButton));
      await tester.pump();
      expect(api.updateCalls, 1);

      completer.complete(api.enrolledUser);
      await tester.pumpAndSettle();
    });

    testWidgets('small viewport scrolls without overflowing', (tester) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _LanguageApi(coursesValue: [_newariCourse]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [backendApiProvider.overrideWithValue(api)],
          child: const MaterialApp(home: LanguageSelectionScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Begin quest'));
      await tester.pumpAndSettle();
      expect(find.text('Begin quest'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('loading failure shows a retry state and disables enrolment', (
      tester,
    ) async {
      final api = _FailingLanguageApi();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [backendApiProvider.overrideWithValue(api)],
          child: const MaterialApp(home: LanguageSelectionScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unable to load languages.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Begin quest'), findsOneWidget);
      final button = tester.widget<GlossaButton>(
        find.widgetWithText(GlossaButton, 'Begin quest'),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('Onboarding routing and account state', () {
    test(
      'authenticated learners resume at language selection until enrolled',
      () {
        expect(
          destinationForAuthenticatedUser(_newUser()),
          AppRoutes.languageSelect,
        );
        expect(
          destinationForAuthenticatedUser(
            _newUser().copyWith(
              activeCourseId: SupportedCourses.englishToNewari,
            ),
          ),
          AppRoutes.town,
        );
      },
    );

    testWidgets('Confirm on character selection opens language selection', (
      tester,
    ) async {
      final api = _LanguageApi(coursesValue: [_newariCourse]);
      final container = ProviderContainer(
        overrides: [backendApiProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      container.read(gameStateProvider.notifier).state = GameState(
        user: _newUser(),
        isAuthenticated: true,
      );

      final router = GoRouter(
        initialLocation: AppRoutes.characterSelect,
        routes: [
          GoRoute(
            path: AppRoutes.characterSelect,
            builder: (context, state) =>
                const CharacterSelectionScreen(isEditing: false),
          ),
          GoRoute(
            path: AppRoutes.languageSelect,
            builder: (context, state) =>
                const Scaffold(body: Text('Language selection reached')),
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

      final confirm = find.text('Confirm');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      expect(find.text('Language selection reached'), findsOneWidget);
    });

    test(
      'enrolment preserves progress and is skipped for the active course',
      () async {
        final api = _LanguageApi(coursesValue: [_newariCourse]);
        final progressUser = _newUser(xp: 310, wordsFound: 24);
        api.enrolledUser = progressUser.copyWith(
          activeCourseId: SupportedCourses.englishToNewari,
        );
        final container = ProviderContainer(
          overrides: [backendApiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);

        container.read(gameStateProvider.notifier).state = GameState(
          user: progressUser,
          isAuthenticated: true,
        );

        await container
            .read(gameStateProvider.notifier)
            .enrollInCourse(SupportedCourses.englishToNewari);

        final state = container.read(gameStateProvider);
        expect(state.user.activeCourseId, SupportedCourses.englishToNewari);
        expect(state.user.xp, 310);
        expect(state.user.wordsFound, 24);
        expect(state.user.heroStats['hp'], 100);
        expect(state.lessons, isNotEmpty);

        await container
            .read(gameStateProvider.notifier)
            .enrollInCourse(SupportedCourses.englishToNewari);
        expect(api.updateCalls, 1);
      },
    );

    test(
      'delayed enrolment cannot overwrite a newer account session',
      () async {
        final api = _LanguageApi(coursesValue: [_newariCourse]);
        final delayedUpdate = Completer<DemoUser>();
        api.updateCompleter = delayedUpdate;
        final container = ProviderContainer(
          overrides: [backendApiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);

        container.read(gameStateProvider.notifier).state = GameState(
          user: _newUser(),
          isAuthenticated: true,
        );

        final pendingEnrolment = container
            .read(gameStateProvider.notifier)
            .enrollInCourse(SupportedCourses.englishToNewari);
        await Future<void>.delayed(Duration.zero);
        expect(api.updateCalls, 1);

        await container
            .read(gameStateProvider.notifier)
            .logIn(email: 'other@glossa.com', password: 'password123');
        expect(container.read(gameStateProvider).user.id, 'other-user');

        delayedUpdate.complete(api.enrolledUser);
        await pendingEnrolment;

        final state = container.read(gameStateProvider);
        expect(state.user.id, 'other-user');
        expect(state.user.name, 'Other Learner');
      },
    );
  });
}

class _FailingLanguageApi extends _LanguageApi {
  @override
  Future<List<Course>> courses() async {
    throw const BackendException('No connection to language service.');
  }
}
