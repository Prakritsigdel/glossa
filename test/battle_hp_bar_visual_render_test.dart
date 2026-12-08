
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glossa_app/features/lessons/widgets/battle_combat.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';

LessonEnemy _enemy() => LessonEnemy.forLesson('L01', isCheckpoint: false, isCapstone: false)!;

Future<void> main() async {
  testWidgets('render hp bar states to png evidence', (tester) async {
    tester.view.physicalSize = const Size(900, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dir = Directory('FINAL_TEST_EVIDENCE/hp_bar_render');
    dir.createSync(recursive: true);

    Future<void> capture(String name, int max, int rem) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFFFFF5D1),
          body: Center(child: RepaintBoundary(
            child: SizedBox(width: 360, child: LessonBattleArena(
              heroIndex: 0, heroLevel: 1, heroClassName: 'Traveler', enemy: _enemy(),
              totalExercises: max, correctAnswers: max-rem, showStatusRow: false,
              enemyHpMax: max, enemyHpRemaining: rem,
            )),
          )),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 900));
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2.0);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${dir.path}/$name.png').writeAsBytesSync(byteData!.buffer.asUint8List());
      });
      final fill = tester.widget<FractionallySizedBox>(find.byKey(const ValueKey('enemy-hp-bar-fill')));
      final trackSize = tester.getSize(find.byKey(const ValueKey('enemy-hp-bar-track')));
      final fillSize = tester.getSize(find.byKey(const ValueKey('enemy-hp-bar-fill')));
      // ignore: avoid_print
      print('EVIDENCE $name factor=${fill.widthFactor} track=${trackSize.width} fillWidth=${fillSize.width}');
    }

    // Required states
    await capture('hp_100pct', 4, 4);
    await capture('hp_75pct', 4, 3);
    await capture('hp_50pct', 4, 2);
    await capture('hp_25pct', 4, 1);
    await capture('hp_0pct', 4, 0);

    // Production-style battle sequence
    await capture('seq_1_initial_full', 6, 6);
    await capture('seq_2_after_correct_answer', 6, 5);
    await capture('seq_3_after_multiple_correct', 6, 3);
    await capture('seq_4_after_incorrect_no_damage', 6, 3); // same remaining HP as seq_3
    await capture('seq_5_final_zero', 6, 0);
    await capture('seq_6_retry_full', 6, 6);
  });
}
