
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/features/lessons/widgets/battle_combat.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';

LessonEnemy _enemy(String name) => LessonEnemy.forLesson('L01', isCheckpoint: false, isCapstone: false)!;

Finder _chip() => find.byKey(const ValueKey('enemy-hp-chip'));
Finder _track() => find.byKey(const ValueKey('enemy-hp-bar-track'));
Finder _fill() => find.byKey(const ValueKey('enemy-hp-bar-fill'));

double _fillFactor(WidgetTester tester) {
  final w = tester.widget<FractionallySizedBox>(_fill());
  return w.widthFactor!;
}

Future<void> _pumpArena(
  WidgetTester tester, {
  required int enemyHpMax,
  required int enemyHpRemaining,
  int totalExercises = 5,
  int correctAnswers = 0,
}) async {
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
            totalExercises: totalExercises,
            showStatusRow: false,
            correctAnswers: correctAnswers,
            enemyHpMax: enemyHpMax,
            enemyHpRemaining: enemyHpRemaining,
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 800));
}

void main() {
  group('enemy HP bar visual rendering', () {
    testWidgets('initial full HP renders full-width colored fill', (tester) async {
      await _pumpArena(tester, enemyHpMax: 5, enemyHpRemaining: 5);
      expect(_chip(), findsOneWidget);
      expect(_fillFactor(tester), 1.0);
      final trackSize = tester.getSize(_track());
      final fillSize = tester.getSize(_fill());
      expect(trackSize.width, 58);
      // Fill occupies the inner track (track minus 2px border on each side).
      expect(fillSize.width, closeTo(trackSize.width - 4, 0.5));
      expect(fillSize.height, greaterThan(0));
    });

    testWidgets('correct answer reduces rendered fill width proportionally', (tester) async {
      await _pumpArena(tester, enemyHpMax: 4, enemyHpRemaining: 4);
      final fullWidth = tester.getSize(_fill()).width;
      await _pumpArena(tester, enemyHpMax: 4, enemyHpRemaining: 3, correctAnswers: 1);
      final reduced = tester.getSize(_fill()).width;
      expect(_fillFactor(tester), closeTo(0.75, 0.001));
      expect(reduced, closeTo(fullWidth * 0.75, 0.5));
      expect(reduced, lessThan(fullWidth));
    });

    testWidgets('multiple correct answers progressively reduce rendered HP', (tester) async {
      await _pumpArena(tester, enemyHpMax: 4, enemyHpRemaining: 4);
      final trackWidth = tester.getSize(_track()).width;
      final innerWidth = trackWidth - 4; // minus 2px border each side
      double? previous;
      for (final remaining in [3, 2, 1, 0]) {
        await _pumpArena(tester, enemyHpMax: 4, enemyHpRemaining: remaining, correctAnswers: 4 - remaining);
        final w = tester.getSize(_fill()).width;
        expect(w, closeTo(innerWidth * (remaining / 4), 0.5));
        if (previous != null) expect(w, lessThan(previous));
        previous = w;
      }
    });

    testWidgets('incorrect answer does not reduce enemy HP', (tester) async {
      await _pumpArena(tester, enemyHpMax: 5, enemyHpRemaining: 4, correctAnswers: 1);
      final before = tester.getSize(_fill()).width;
      await _pumpArena(tester, enemyHpMax: 5, enemyHpRemaining: 4, correctAnswers: 1);
      expect(tester.getSize(_fill()).width, closeTo(before, 0.01));
      expect(_fillFactor(tester), closeTo(0.8, 0.001));
    });

    testWidgets('widget rebuild does not reset displayed HP', (tester) async {
      await _pumpArena(tester, enemyHpMax: 5, enemyHpRemaining: 3, correctAnswers: 2);
      final before = tester.getSize(_fill()).width;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getSize(_fill()).width, closeTo(before, 0.01));
    });

    testWidgets('final HP reaches zero (empty fill)', (tester) async {
      await _pumpArena(tester, enemyHpMax: 4, enemyHpRemaining: 0, correctAnswers: 4);
      expect(_fillFactor(tester), 0.0);
      expect(tester.getSize(_fill()).width, closeTo(0.0, 0.1));
    });

    testWidgets('retry initializes full enemy HP', (tester) async {
      await _pumpArena(tester, enemyHpMax: 5, enemyHpRemaining: 0, correctAnswers: 5);
      expect(_fillFactor(tester), 0.0);
      await _pumpArena(tester, enemyHpMax: 5, enemyHpRemaining: 5, correctAnswers: 0);
      expect(_fillFactor(tester), 1.0);
      final trackWidth = tester.getSize(_track()).width;
      expect(tester.getSize(_fill()).width, closeTo(trackWidth - 4, 0.5));
    });

    testWidgets('outer track width stays fixed and colors are distinguishable', (tester) async {
      await _pumpArena(tester, enemyHpMax: 4, enemyHpRemaining: 4);
      final trackWidth = tester.getSize(_track()).width;
      final trackWidget = tester.widget<Container>(_track());
      final trackDec = trackWidget.decoration as BoxDecoration;
      expect(trackDec.color, const Color(0xFFF3E7C2));

      // fill is red
      final fillBox = tester.widget<ColoredBox>(find.descendant(of: _fill(), matching: find.byType(ColoredBox)).first);
      expect(fillBox.color, GlossaColors.redAction);
      expect(trackDec.color, isNot(fillBox.color));

      for (final remaining in [3, 2, 1, 0]) {
        await _pumpArena(tester, enemyHpMax: 4, enemyHpRemaining: remaining, correctAnswers: 4 - remaining);
        expect(tester.getSize(_track()).width, trackWidth);
      }
    });
  });
}
