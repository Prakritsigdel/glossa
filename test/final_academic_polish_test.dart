import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:glossa_app/core/validation/email_validator.dart';
import 'package:glossa_app/features/authentication/screens/login_screen.dart';
import 'package:glossa_app/features/authentication/screens/signup_screen.dart';

import 'package:glossa_app/features/onboarding/screens/welcome_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('email validation', () {
    test('accepts common, academic and organizational domains', () {
      const valid = [
        'learner@gmail.com',
        'learner@yahoo.com',
        'learner@outlook.com',
        'student@patancollege.edu.np',
        'student@beds.ac.uk',
        'admin@example.org',
        'admin@example.net',
      ];
      for (final email in valid) {
        expect(EmailValidator.validate(email), isNull, reason: email);
      }
    });

    test('rejects malformed addresses', () {
      const invalid = [
        '',
        'no-at-example.com',
        '@example.com',
        'missing@',
        'spaces in@example.com',
        'learner@example',
      ];
      for (final email in invalid) {
        expect(EmailValidator.validate(email), isNotNull, reason: email);
      }
    });

    test('trims surrounding whitespace during validation', () {
      expect(EmailValidator.validate('  learner@example.com  '), isNull);
    });
  });

  group('academic onboarding UI', () {
    testWidgets('welcome screen keeps approved branding with accurate subtitle', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: WelcomeScreen()),
      );
      expect(find.textContaining('real recordings'), findsNothing);
      expect(find.text('Hear the\nlanguage of\nhome.'), findsOneWidget);
      expect(
        find.text(
          "Short, interactive lessons that bring Nepal's languages closer to home.",
        ),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.school_rounded), findsNothing);
      expect(find.text('New Game'), findsOneWidget);
      expect(find.text('Continue Game'), findsOneWidget);
    });

    testWidgets('signup removes the non-functional Google control', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: SignupScreen())),
      );
      expect(find.text('Link with Google'), findsNothing);
      expect(find.text('or'), findsNothing);
      expect(find.text('Start adventure'), findsOneWidget);
    });

    testWidgets('login clearly marks password reset unavailable', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: LoginScreen())),
      );
      await tester.tap(find.text('Lost your code?'));
      await tester.pumpAndSettle();
      expect(
        find.text('Password reset is not implemented in this academic version.'),
        findsOneWidget,
      );
    });

    testWidgets('affected auth screens remain usable at small sizes', (
      tester,
    ) async {
      const screens = [
        ('welcome', WelcomeScreen()),
        ('signup', SignupScreen()),
      ];
      for (final size in const [
        Size(320, 568),
        Size(360, 640),
        Size(430, 932),
      ]) {
        for (final scale in const [1.0, 1.3]) {
          await tester.binding.setSurfaceSize(size);
          for (final (name, screen) in screens) {
            await tester.pumpWidget(
              ProviderScope(
                child: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: MaterialApp(home: screen),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final exception = tester.takeException();
            expect(
              exception,
              isNull,
              reason: '$name failed at $size with text scale $scale: $exception',
            );
          }
        }
      }
      await tester.binding.setSurfaceSize(null);
    });
  });
}