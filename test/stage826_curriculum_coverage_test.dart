import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glossa_app/core/widgets/simple_illustration.dart';
import 'package:glossa_app/features/lessons/screens/lesson_runner_screen.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';
import 'package:glossa_app/shared/repositories/backend_api.dart';

class _OfflineApi extends BackendApi {
  @override
  Future<String?> get token async => null;

  @override
  Future<Map<String, dynamic>> answerExercise(
    String lessonId,
    Map<String, dynamic> answer,
  ) async {
    final pairs = answer['selected_pairs'];
    if (pairs != null && pairs is Map) {
      return {
        'correct': true,
        'pair_correct': true,
        'is_final': false,
        'matched_pairs': Map<String, String>.from(pairs),
        'xp_earned': 0,
        'mistake_count': 0,
        'correct_answer': null,
      };
    }
    return {
      'correct': true,
      'is_final': true,
      'matched_pairs': <String, String>{},
      'xp_earned': 0,
      'mistake_count': 0,
      'correct_answer': null,
    };
  }
}

String _defaultInstruction(String typeString) {
  switch (typeString) {
    case 'matchWords':
      return 'Match the words';
    case 'fillBlank':
      return 'Fill in the blank';
    case 'pictureToWord':
      return 'Name the picture';
    case 'wordToPicture':
      return 'Pick the picture';
    case 'translate':
      return 'Translate the word';
    case 'wordOrder':
      return 'Build the sentence';
    case 'dialogueComplete':
      return 'Complete the dialogue';
    default:
      return 'Complete the exercise';
  }
}

/// The curriculum stores words by id; the app resolves them into text.
final Map<String, Map<String, dynamic>> _wordsById = {
  for (final word in List<Map<String, dynamic>>.from(
    _loadCurriculumSync()['words'] as List,
  ))
    word['id'] as String: word,
};

AnswerOption _optionFromWord(String id, String wordId, String exerciseId) {
  final word = _wordsById[wordId];
  if (word == null) {
    throw StateError('$exerciseId references the unknown word $wordId');
  }
  return AnswerOption(
    id: id,
    text: word['newari'] as String,
    isDevanagari: true,
    romanization: word['roman'] as String?,
    meaning: word['english'] as String?,
  );
}

Exercise _exerciseFromJson(Map<String, dynamic> source, String lessonId) {
  final id = source['id'] as String;
  final typeString = source['type'] as String;
  final type = ExerciseType.values.firstWhere(
    (e) => e.name == typeString,
    orElse: () => ExerciseType.fillBlank,
  );
  final instruction =
      (source['instruction'] as String?) ?? _defaultInstruction(typeString);
  final prompt = source['prompt'] as String?;
  final imageKey = source['image_key'] as String?;

  List<AnswerOption> options = [];
  List<AnswerOption> wordTiles = [];
  List<Map<String, dynamic>>? dialogueStructure;
  if (typeString == 'matchWords') {
    final pairs = source['pairs'] as List;
    for (final pair in pairs) {
      final pairMap = pair as Map<String, dynamic>;
      options.add(
        AnswerOption(
          id: '$id-D-${pairMap['word_id']}',
          text: pairMap['newari'] as String,
          isDevanagari: true,
          romanization: pairMap['roman'] as String?,
        ),
      );
      options.add(
        AnswerOption(
          id: '$id-E-${pairMap['word_id']}',
          text: pairMap['english'] as String,
          isDevanagari: false,
        ),
      );
    }
  } else if (typeString == 'pictureToWord' || typeString == 'wordToPicture') {
    final opts = (source['options'] as List?) ?? const [];
    for (var i = 0; i < opts.length; i++) {
      final opt = opts[i] as Map<String, dynamic>;
      final optText = opt['text'] as String?;
      final optionNum = i + 1;
      options.add(
        AnswerOption(
          id: '$id-O$optionNum',
          text: optText ?? opt['image_key'] as String? ?? 'Option $optionNum',
          isDevanagari: true,
          romanization: opt['roman'] as String?,
          imageKey: opt['image_key'] as String?,
        ),
      );
    }
  } else if (typeString == 'translate' || typeString == 'wordOrder') {
    // Word-tile exercises reference the curriculum vocabulary by id.
    final opts = source['options'] as List;
    for (var i = 0; i < opts.length; i++) {
      final opt = opts[i] as Map<String, dynamic>;
      options.add(
        _optionFromWord('$id-O${i + 1}', opt['word_id'] as String, id),
      );
    }
    final tiles = (source['word_tiles'] as List?) ?? const [];
    for (final tile in tiles) {
      final tileMap = tile as Map<String, dynamic>;
      wordTiles.add(
        _optionFromWord(
          '$id-${tileMap['id']}',
          tileMap['word_id'] as String,
          id,
        ),
      );
    }
  } else if (typeString == 'dialogueComplete') {
    final opts = source['options'] as List;
    for (var i = 0; i < opts.length; i++) {
      final opt = opts[i] as Map<String, dynamic>;
      options.add(
        _optionFromWord(
          '$id-D-${opt['word_id']}',
          opt['word_id'] as String,
          id,
        ),
      );
    }
    // The runtime dialogue structure carries exactly one blank that the
    // learner has to fill with one of the shared options.
    final lines = source['dialogue_structure'] as List;
    final blankIndex = lines.indexWhere(
      (line) => (line as Map<String, dynamic>)['missing'] == true,
    );
    final answerWordId =
        opts[(source['answer_index'] as int? ?? 0)]['word_id'] as String;
    dialogueStructure = <Map<String, dynamic>>[];
    for (var index = 0; index < lines.length; index++) {
      final line = Map<String, dynamic>.from(lines[index] as Map);
      if (index == blankIndex) {
        line['blank'] = <String, dynamic>{
          'id': '$id-blank-1',
          'hint_en': _wordsById[answerWordId]?['english'] as String? ?? '',
          'target_word_id': answerWordId,
        };
      }
      dialogueStructure.add(line);
    }
  } else {
    final opts = source['options'] as List;
    for (var i = 0; i < opts.length; i++) {
      final opt = opts[i] as Map<String, dynamic>;
      final optionNum = i + 1;
      options.add(
        AnswerOption(
          id: '$id-O$optionNum',
          text: opt['text'] as String,
          isDevanagari: opt['roman'] != null,
          romanization: opt['roman'] as String?,
          imageKey: opt['image_key'] as String?,
        ),
      );
    }
  }

  return Exercise(
    id: id,
    type: type,
    instruction: instruction,
    prompt: prompt,
    imageKey: imageKey,
    options: options,
    wordTiles: wordTiles,
    dialogueStructure: dialogueStructure,
    newariScript: source['newari_script'] as String?,
    romanization: source['romanization'] as String?,
    layout: source['layout'] as Map<String, dynamic>?,
  );
}

Map<String, dynamic> _loadCurriculumSync() {
  final file = File('newari_lessons_content.json');
  final content = file.readAsStringSync(encoding: utf8);
  return jsonDecode(content) as Map<String, dynamic>;
}

final Map<String, dynamic> _curriculum = _loadCurriculumSync();

final List<Map<String, dynamic>> _lessons = List<Map<String, dynamic>>.from(
  _curriculum['lessons'] as List,
);

final int _totalExercises = _lessons.fold<int>(
  0,
  (sum, lesson) => sum + (lesson['exercises'] as List).length,
);

void main() {
  group('Stage 8.2.6 — Full curriculum widget coverage '
      '(all $_totalExercises exercises)', () {
    test('curriculum loads with expected totals', () {
      expect(_lessons, isNotEmpty);

      // The JSON is the source of truth: exercise counts, XP totals and
      // unique ids must stay internally consistent, not match a fixed
      // lesson count.
      final exerciseIds = <String>{};
      for (final lesson in _lessons) {
        final exercises = List<Map<String, dynamic>>.from(
          lesson['exercises'] as List,
        );
        expect(
          exercises,
          hasLength(lesson['exercise_count']),
          reason: "${lesson['id']} exercise_count must match its content",
        );
        exerciseIds.addAll(
          exercises.map((exercise) => exercise['id'] as String),
        );
      }
      expect(
        exerciseIds.length,
        _totalExercises,
        reason: 'exercise ids must be unique across the curriculum',
      );

      final declaredTotals =
          (_curriculum['progression'] as Map<String, dynamic>)['totals']
              as Map<String, dynamic>;
      expect(
        _totalExercises,
        declaredTotals['exercises'],
        reason: 'exercise total must match progression.totals.exercises',
      );
    });

    for (final lesson in _lessons) {
      final lessonId = lesson['id'] as String;
      final exercises = List<Map<String, dynamic>>.from(
        lesson['exercises'] as List,
      );

      for (final exerciseSource in exercises) {
        final exerciseId = exerciseSource['id'] as String;
        final typeString = exerciseSource['type'] as String;

        testWidgets('$lessonId $exerciseId ($typeString) renders and interacts', (
          tester,
        ) async {
          final exercise = _exerciseFromJson(exerciseSource, lessonId);

          // 1. Payload deserialization: Exercise object created correctly
          expect(exercise.id, exerciseId);
          expect(exercise.options.isNotEmpty, isTrue);
          expect(exercise.instruction.isNotEmpty, isTrue);

          // 2. Unique option IDs
          final optionIds = exercise.options.map((o) => o.id).toList();
          expect(optionIds.toSet().length, optionIds.length);

          // 3. Valid illustration references for illustration-based types
          if (typeString == 'pictureToWord') {
            expect(
              SimpleIllustration.supports(exercise.imageKey),
              isTrue,
              reason:
                  '$exerciseId illustration key ${exercise.imageKey} not supported',
            );
          } else if (typeString == 'wordToPicture') {
            for (final option in exercise.options) {
              if (option.imageKey != null) {
                expect(
                  SimpleIllustration.supports(option.imageKey!),
                  isTrue,
                  reason:
                      '$exerciseId option ${option.id} illustration ${option.imageKey} not supported',
                );
              }
            }
          }

          // 4. Match words: balanced Devanagari/English options
          if (typeString == 'matchWords') {
            final devCount = exercise.options
                .where((o) => o.isDevanagari)
                .length;
            final engCount = exercise.options.length - devCount;
            expect(devCount, engCount);
            expect(devCount, greaterThan(0));
          }

          final container = ProviderContainer(
            overrides: [backendApiProvider.overrideWithValue(_OfflineApi())],
          );
          addTearDown(container.dispose);
          container.read(gameStateProvider.notifier).state = container
              .read(gameStateProvider)
              .copyWith(activeLessonId: lessonId, exercises: [exercise]);

          await tester.binding.setSurfaceSize(const Size(360, 720));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: const MaterialApp(home: LessonRunnerScreen()),
            ),
          );
          await tester.pumpAndSettle();

          // 5. No runtime exceptions
          expect(tester.takeException(), isNull);

          // 6. Exercise renders with its type-specific instruction label
          final expectedLabel = _defaultInstruction(typeString);
          expect(find.text(expectedLabel), findsOneWidget);

          // 7. Answer options are findable and tappable
          if (exercise.options.isNotEmpty) {
            final firstOption = exercise.options.first;
            await tester.ensureVisible(find.text(firstOption.text));
            await tester.tap(find.text(firstOption.text).first);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }

          // 8. Matching: verify pair selection works
          if (typeString == 'matchWords' && exercise.options.length >= 2) {
            final devOptions = exercise.options
                .where((o) => o.isDevanagari)
                .toList();
            final engOptions = exercise.options
                .where((o) => !o.isDevanagari)
                .toList();
            if (devOptions.isNotEmpty && engOptions.isNotEmpty) {
              await tester.tap(find.text(devOptions.first.text).first);
              await tester.pump();
              await tester.tap(find.text(engOptions.first.text).first);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
          }
        });
      }
    }
  });
}
