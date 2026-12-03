import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';

/// The enemy roster must cover the authoritative v2 curriculum: every lesson
/// gets a sprite, checkpoint lessons get boss encounters and the capstone is
/// the final boss — all derived from the curriculum flags, not hardcoded
/// lesson numbers.
void main() {
  final curriculum = jsonDecode(
    File('newari_lessons_content.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final lessons = List<Map<String, dynamic>>.from(
    curriculum['lessons'] as List,
  );
  final lastLessonId = lessons.last['id'] as String;

  group('LessonEnemy curriculum coverage', () {
    test('every curriculum lesson has an enemy sprite and name', () {
      expect(
        LessonEnemy.byLessonId.keys,
        containsAll(lessons.map((lesson) => lesson['id'])),
      );
      for (final lesson in lessons) {
        final enemy = LessonEnemy.forLesson(lesson['id'] as String);
        expect(enemy, isNotNull, reason: "${lesson['id']} has no enemy");
        expect(enemy!.name, isNotEmpty, reason: "${lesson['id']} has no name");
        expect(
          File(enemy.asset).existsSync(),
          isTrue,
          reason: '${enemy.asset} does not exist on disk',
        );
      }
    });

    test('checkpoint lessons resolve to bosses via curriculum flags', () {
      for (final lesson in lessons) {
        final isCheckpoint = lesson['is_checkpoint'] as bool? ?? false;
        final enemy = LessonEnemy.forLesson(
          lesson['id'] as String,
          isCheckpoint: isCheckpoint,
        );
        expect(
          enemy!.isBoss,
          isCheckpoint,
          reason: "${lesson['id']} boss flag must follow is_checkpoint",
        );
        expect(enemy.isFinalBoss, isFalse);
      }
    });

    test('capstone resolves to the final boss, not any other lesson', () {
      final capstone = LessonEnemy.forLesson(lastLessonId, isCapstone: true);
      expect(capstone!.isFinalBoss, isTrue);
      expect(capstone.isBoss, isTrue);

      for (final lesson in lessons) {
        if (lesson['id'] == lastLessonId) continue;
        final enemy = LessonEnemy.forLesson(lesson['id'] as String);
        expect(
          enemy!.isFinalBoss,
          isFalse,
          reason: "${lesson['id']} must not be the final boss",
        );
      }
    });
  });
}
