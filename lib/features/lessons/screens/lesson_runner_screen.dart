import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:glossa_app/app/router/app_router.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/core/widgets/simple_illustration.dart';
import 'package:glossa_app/features/lessons/widgets/battle_combat.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_battle.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';
import 'package:glossa_app/features/lessons/widgets/translate_widget.dart';
import 'package:glossa_app/features/lessons/widgets/word_order_widget.dart';
import 'package:glossa_app/features/lessons/widgets/dialogue_complete_widget.dart';
import 'package:glossa_app/features/progression/widgets/result_milestones.dart';
import 'package:glossa_app/features/progression/widgets/victory_celebration.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

String _createSubmissionId() =>
    '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';

/// Splits answer options into rows of at most [size] cards so every row can
/// render balanced, evenly sized cards.
List<List<T>> _partitionRows<T>(List<T> items, int size) {
  final rows = <List<T>>[];
  for (var index = 0; index < items.length; index += size) {
    rows.add(items.sublist(index, (index + size).clamp(0, items.length)));
  }
  return rows;
}

class MatchWordsShuffleResult {
  const MatchWordsShuffleResult({
    required this.devanagari,
    required this.english,
  });

  final List<AnswerOption> devanagari;
  final List<AnswerOption> english;
}

class MatchWordsRandomizer {
  static MatchWordsShuffleResult randomize({
    required List<AnswerOption> options,
    Map<String, String> pairs = const {},
    Random? random,
  }) {
    final rng = random ?? Random();
    final devanagari = options.where((option) => option.isDevanagari).toList()
      ..shuffle(rng);
    final english = options.where((option) => !option.isDevanagari).toList()
      ..shuffle(rng);

    if (pairs.isNotEmpty && english.length > 1) {
      for (var shift = 0; shift < english.length; shift++) {
        final rotated = [...english.skip(shift), ...english.take(shift)];
        var aligned = false;
        final count = devanagari.length < rotated.length
            ? devanagari.length
            : rotated.length;
        for (var index = 0; index < count; index++) {
          if (pairs[devanagari[index].id] == rotated[index].id) {
            aligned = true;
            break;
          }
        }
        if (!aligned) {
          return MatchWordsShuffleResult(
            devanagari: devanagari,
            english: rotated,
          );
        }
      }
    }

    return MatchWordsShuffleResult(devanagari: devanagari, english: english);
  }
}

class LessonRunnerScreen extends ConsumerStatefulWidget {
  const LessonRunnerScreen({super.key});

  @override
  ConsumerState<LessonRunnerScreen> createState() => _LessonRunnerScreenState();
}

class _LessonRunnerScreenState extends ConsumerState<LessonRunnerScreen> {
  bool _completing = false;
  bool _advancing = false;
  bool _celebrating = false;
  bool _navigationStarted = false;
  int _celebrationRun = 0;
  int? _celebrationHeroIndex;
  int? _celebrationHeroLevel;
  String? _celebrationHeroClassName;
  int? _lastCombatEnemyHpRemaining;
  Future<void> _combatQueue = Future<void>.value();
  final GlobalKey<LessonBattleArenaState> _arenaKey =
      GlobalKey<LessonBattleArenaState>();

  /// Visual-only combat: called once per backend-accepted answer outcome.
  ///
  /// Accepted outcomes are serialized so a fast matching exercise cannot
  /// overlap attacks, while no accepted outcome is silently discarded. The
  /// authoritative battle HP is captured when the outcome is accepted (not
  /// when the queued animation finally starts) so damage drains at impact.
  Future<void> _handleBattleOutcome(bool correct) {
    final gs = ref.read(gameStateProvider);
    final validatedCorrectAnswers = gs.correctAnswersInLesson;
    final hasBattleHp = gs.enemyHpMax > 0;
    final enemyHpRemaining = hasBattleHp
        ? gs.enemyHpRemaining
        : (gs.exercises.length - gs.correctAnswersInLesson).clamp(0, gs.exercises.length);
    final previousHp = _lastCombatEnemyHpRemaining ?? enemyHpRemaining;
    final hpDropped = enemyHpRemaining < previousHp;
    // For fallback (no strict HP), treat any correct answer as damage when count increased.
    final fallbackDamage = !hasBattleHp && correct && hpDropped;
    final effectiveApplyDamage = hasBattleHp ? (correct && hpDropped) : fallbackDamage;
    _lastCombatEnemyHpRemaining = enemyHpRemaining;

    final next = _combatQueue.then(
      (_) => _performBattleOutcome(
        correct,
        validatedCorrectAnswers: validatedCorrectAnswers,
        enemyHpRemaining: enemyHpRemaining,
        applyDamage: effectiveApplyDamage,
      ),
    );
    _combatQueue = next.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return next;
  }

  Future<void> _performBattleOutcome(
    bool correct, {
    required int validatedCorrectAnswers,
    required int enemyHpRemaining,
    required bool applyDamage,
  }) async {
    final arena = _arenaKey.currentState;
    if (arena == null) return;
    if (correct) {
      await arena.runHeroAttack(
        validatedCorrectAnswers: validatedCorrectAnswers,
        enemyHpRemaining: enemyHpRemaining,
        applyDamage: applyDamage,
      );
    } else {
      await arena.runEnemyAttack();
    }
    if (!mounted) return;
    final gs = ref.read(gameStateProvider);
    if (gs.isDefeated) {
      await _showDefeatFlow();
    }
  }

  @override
  void initState() {
    super.initState();
    final gs = ref.read(gameStateProvider);
    _lastCombatEnemyHpRemaining = gs.enemyHpMax > 0
        ? gs.enemyHpRemaining
        : (gs.exercises.length - gs.correctAnswersInLesson).clamp(0, gs.exercises.length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = ref.read(gameStateProvider);
      if (current.isDefeated) {
        unawaited(_showDefeatFlow());
        return;
      }
      if (current.needsCompletion) {
        unawaited(_completeSavedRun());
      }
    });
  }

  bool _defeatDialogShown = false;

  Future<void> _showDefeatFlow() async {
    if (!mounted || _defeatDialogShown) return;
    _defeatDialogShown = true;
    await _combatQueue.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    if (!mounted) return;
    ref.read(gameStateProvider.notifier).markDefeatedResult();
    context.go(AppRoutes.levelUp);
  }

  void _showLeaveDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Leave lesson?'),
        content: const Text(
          'Your lesson progress is saved after you finish all exercises. Leaving now will restart this lesson next time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Stay'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              unawaited(() async {
                try {
                  await ref
                      .read(gameStateProvider.notifier)
                      .abandonCurrentLessonRun();
                } catch (_) {
                  // Starting the lesson again also discards any stale run.
                }
                if (!mounted) return;
                ref.read(gameStateProvider.notifier).resetLesson();
                context.go(AppRoutes.townLoading);
              }());
            },
            child: const Text('Leave'),
          ),
        ],
      ),
    );
  }

  Future<void> _continue() async {
    final notifier = ref.read(gameStateProvider.notifier);
    final gs = ref.read(gameStateProvider);
    if (_advancing || _completing) return;
    if (gs.isDefeated) {
      await _showDefeatFlow();
      return;
    }
    if (gs.isReviewingMistakes) {
      setState(() => _advancing = true);
      try {
        final queue = await notifier.refreshReviewQueue();
        if (!mounted) return;
        if (queue.isEmpty) {
          await _completeSavedRun();
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.toString())));
        }
      } finally {
        if (mounted) setState(() => _advancing = false);
      }
      return;
    }
    if (gs.currentExerciseIndex < gs.exercises.length - 1) {
      notifier.nextExercise();
      return;
    }
    setState(() => _advancing = true);
    try {
      final queue = await notifier.refreshReviewQueue();
      if (!mounted) return;
      if (queue.isNotEmpty) {
        notifier.beginMistakeReview(queue);
        return;
      }
      await _completeSavedRun();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    } finally {
      if (mounted) setState(() => _advancing = false);
    }
  }

  Future<void> _completeSavedRun() async {
    // `_continue()` intentionally holds `_advancing` while delegating here;
    // duplicate calls are prevented by `_completing` and by the caller's own
    // `_advancing` guard.
    if (_completing || _celebrating) return;
    if (ref.read(gameStateProvider).isDefeated) {
      await _showDefeatFlow();
      return;
    }
    // Capture the pre-completion identity: `completeLesson()` refreshes the
    // profile from the backend and may already report the evolved class/level.
    final celebrationHero = ref.read(gameStateProvider).user;
    setState(() => _completing = true);
    try {
      await ref.read(gameStateProvider.notifier).completeLesson();
      if (!mounted) return;
      // Show the final combat beat before the celebration; completion,
      // rewards and navigation destinations are unchanged. A failed
      // checkpoint plays the hero defeat, never an enemy defeat or victory.
      final passed = ref.read(gameStateProvider).lastPassed;
      final arena = _arenaKey.currentState;
      if (arena != null) {
        if (passed) {
          await arena.playEnemyDefeat();
        } else {
          await arena.playHeroDefeat();
        }
      }
      if (!mounted) return;
      if (passed) {
        setState(() {
          _celebrating = true;
          _celebrationRun++;
          _celebrationHeroIndex = celebrationHero.heroIndex;
          _celebrationHeroLevel = celebrationHero.level;
          _celebrationHeroClassName = celebrationHero.heroClassName;
        });
      } else {
        _goToResults();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _completing = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  /// Navigates to results exactly once, even if the victory timeline or a
  /// rapid tap tries to finish twice.
  void _goToResults() {
    if (!mounted || _navigationStarted) return;
    setState(() => _navigationStarted = true);
    ref.invalidate(townMapProvider);
    context.go(AppRoutes.levelUp);
  }

  void _handleVictoryFinished() {
    if (!mounted || !_celebrating || _navigationStarted) return;
    setState(() => _celebrating = false);
    _goToResults();
  }

  @override
  Widget build(BuildContext context) {
    final gs = ref.watch(gameStateProvider);
    final lesson = ref.watch(activeLessonProvider);
    if (gs.isDefeated && !_defeatDialogShown && !_celebrating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_showDefeatFlow());
      });
    }
    if (_celebrating) {
      return VictoryCelebrationOverlay(
        key: ValueKey('victory-$_celebrationRun'),
        heroIndex: _celebrationHeroIndex ?? gs.user.heroIndex,
        heroLevel: _celebrationHeroLevel ?? gs.user.level,
        heroClassName: _celebrationHeroClassName ?? gs.user.heroClassName,
        creditedXp: gs.lastXpEarned,
        isReplay: gs.lastAlreadyCompleted,
        milestones: lessonMilestones(
          gs,
          isCheckpoint: lesson?.isCheckpoint ?? false,
        ),
        onFinished: _handleVictoryFinished,
      );
    }
    if (gs.exercises.isEmpty) {
      return Scaffold(
        backgroundColor: GlossaColors.creamBackground,
        body: SafeArea(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('No exercises found for this lesson.'),
                const SizedBox(height: Spacing.md),
                GlossaButton(
                  label: 'Back to Town',
                  onPressed: () => context.go(AppRoutes.townLoading),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Exercise? exercise;
    var currentStep = 0;
    var totalSteps = 0;
    if (gs.isReviewingMistakes) {
      final reviewId = gs.reviewQueue.isEmpty ? null : gs.reviewQueue.first;
      for (final item in gs.exercises) {
        if (item.id == reviewId) {
          exercise = item;
          break;
        }
      }
      final completedReviews = gs.reviewTotalCount - gs.reviewQueue.length;
      totalSteps = gs.reviewTotalCount;
      currentStep = completedReviews + 1;
    } else if (gs.currentExerciseIndex >= 0 &&
        gs.currentExerciseIndex < gs.exercises.length) {
      exercise = gs.exercises[gs.currentExerciseIndex];
      totalSteps = gs.exercises.length;
      currentStep = gs.currentExerciseIndex + 1;
    }
    if (exercise == null) {
      if (_completing ||
          _advancing ||
          gs.needsCompletion ||
          gs.lessonComplete) {
        return const Scaffold(
          backgroundColor: GlossaColors.creamBackground,
          body: SafeArea(child: Center(child: CircularProgressIndicator())),
        );
      }
      return Scaffold(
        backgroundColor: GlossaColors.creamBackground,
        body: SafeArea(
          child: _ExerciseUnavailable(
            message:
                'This lesson is out of sync. Return to Town and try again.',
          ),
        ),
      );
    }

    final enemy = LessonEnemy.forLesson(
      gs.activeLessonId,
      isCheckpoint: lesson?.isCheckpoint ?? false,
      isCapstone: lesson?.isCapstone ?? false,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _showLeaveDialog();
      },
      child: Scaffold(
        backgroundColor: GlossaColors.creamBackground,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.pagePadding,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: Spacing.sm),
                LessonBattleHud(
                  heroIndex: gs.user.heroIndex,
                  heroLevel: gs.user.level,
                  heroName: gs.user.name,
                  enemy: enemy,
                  currentStep: currentStep,
                  totalSteps: totalSteps,
                  exerciseXp: exercise.xp,
                  rematch: gs.isReviewingMistakes,
                  statusLabel: gs.isReviewingMistakes
                      ? 'Review $currentStep of $totalSteps'
                      : 'Step $currentStep of $totalSteps',
                  onLeave: _showLeaveDialog,
                  maxLives: gs.maxLives,
                  livesRemaining: gs.livesRemaining,
                  enemyHpMax: gs.enemyHpMax > 0 ? gs.enemyHpMax : null,
                  enemyHpRemaining: gs.enemyHpMax > 0 ? gs.enemyHpRemaining : null,
                  // The registry-driven combat arena is hosted inside the
                  // new battlefield container, so there is exactly one
                  // battlefield and one rendering per character.
                  battlefield: LessonBattleArena(
                    key: _arenaKey,
                    showBackdrop: false,
                    showStatusRow: false,
                    groundLineFactor: 0.18,
                    heroIndex: gs.user.heroIndex,
                    heroLevel: gs.user.level,
                    heroClassName: gs.user.heroClassName,
                    enemy: enemy,
                    totalExercises: gs.exercises.length,
                    correctAnswers: gs.correctAnswersInLesson,
                    enemyHpMax: gs.enemyHpMax > 0 ? gs.enemyHpMax : null,
                    enemyHpRemaining: gs.enemyHpMax > 0 ? gs.enemyHpRemaining : null,
                    statusLabel: gs.isReviewingMistakes
                        ? 'Review'
                        : 'Step $currentStep of $totalSteps',
                    reviewingMistakes: gs.isReviewingMistakes,
                  ),
                ),
                const SizedBox(height: Spacing.md),
                Expanded(
                  child: _completing || _advancing || gs.needsCompletion
                      ? const Center(child: CircularProgressIndicator())
                      : _buildExercise(
                          exercise,
                          gs,
                          enemy?.name ?? 'the enemy',
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExercise(
    Exercise exercise,
    GameState gameState,
    String enemyName,
  ) {
    void onContinue() => unawaited(_continue());
    final problem = _exerciseProblem(exercise);
    if (problem != null) {
      return _ExerciseUnavailable(message: problem);
    }

    switch (exercise.type) {
      case ExerciseType.matchWords:
        return _MatchWordsExercise(
          key: ValueKey('${exercise.id}-${gameState.isReviewingMistakes}'),
          exercise: exercise,
          enemyName: enemyName,
          onContinue: onContinue,
          onOutcome: _handleBattleOutcome,
        );
      case ExerciseType.fillBlank:
        return _ChoiceExercise(
          key: ValueKey(
            '${exercise.id}-${gameState.isReviewingMistakes}-${gameState.reviewRetryNonce}',
          ),
          exercise: exercise,
          fillBlank: true,
          review: gameState.isReviewingMistakes,
          onContinue: onContinue,
          onOutcome: _handleBattleOutcome,
        );
      case ExerciseType.pictureToWord:
        return _ChoiceExercise(
          key: ValueKey(
            '${exercise.id}-${gameState.isReviewingMistakes}-${gameState.reviewRetryNonce}',
          ),
          exercise: exercise,
          fillBlank: false,
          review: gameState.isReviewingMistakes,
          onContinue: onContinue,
          onOutcome: _handleBattleOutcome,
        );
      case ExerciseType.wordToPicture:
        return _WordToPictureExercise(
          key: ValueKey(
            '${exercise.id}-${gameState.isReviewingMistakes}-${gameState.reviewRetryNonce}',
          ),
          exercise: exercise,
          review: gameState.isReviewingMistakes,
          onContinue: onContinue,
          onOutcome: _handleBattleOutcome,
        );
      case ExerciseType.translate:
        return TranslateContent(
          key: ValueKey(
            '${exercise.id}-${gameState.isReviewingMistakes}-${gameState.reviewRetryNonce}',
          ),
          exercise: exercise,
          enemyName: enemyName,
          onComplete: onContinue,
          review: gameState.isReviewingMistakes,
          onOutcome: _handleBattleOutcome,
        );
      case ExerciseType.wordOrder:
        return WordOrderContent(
          key: ValueKey(
            '${exercise.id}-${gameState.isReviewingMistakes}-${gameState.reviewRetryNonce}',
          ),
          exercise: exercise,
          onComplete: onContinue,
          review: gameState.isReviewingMistakes,
          onOutcome: _handleBattleOutcome,
        );
      case ExerciseType.dialogueComplete:
        return DialogueCompleteContent(
          key: ValueKey('${exercise.id}-${gameState.isReviewingMistakes}'),
          exercise: exercise,
          onComplete: onContinue,
          review: gameState.isReviewingMistakes,
          onOutcome: _handleBattleOutcome,
        );
    }
  }

  String? _exerciseProblem(Exercise exercise) {
    final optionIds = exercise.options.map((option) => option.id).toSet();
    if (optionIds.length != exercise.options.length) {
      return 'This exercise has duplicate answer choices and cannot be shown.';
    }

    switch (exercise.type) {
      case ExerciseType.matchWords:
        final newariCount = exercise.options
            .where((option) => option.isDevanagari)
            .length;
        final englishCount = exercise.options.length - newariCount;
        if (newariCount == 0 ||
            englishCount == 0 ||
            newariCount != englishCount) {
          return 'The matching choices for this exercise are incomplete.';
        }
        break;
      case ExerciseType.fillBlank:
        final layout = exercise.layout;
        final sentence = layout?['sentence'];
        final tile = layout?['tile'];
        final hasBlank =
            sentence is List &&
            sentence.whereType<Map>().any((part) => part['blank'] == true);
        if (exercise.options.isEmpty ||
            !hasBlank ||
            (tile != null && tile is! Map)) {
          return 'The answer choices or blank for this exercise are missing.';
        }
        break;
      case ExerciseType.pictureToWord:
        if (exercise.options.isEmpty) {
          return 'The answer choices for this exercise are missing.';
        }
        if (!SimpleIllustration.supports(exercise.imageKey)) {
          return 'The illustration for this exercise is unavailable.';
        }
        break;
      case ExerciseType.wordToPicture:
        if (exercise.options.isEmpty) {
          return 'The answer choices for this exercise are missing.';
        }
        if (exercise.options.any(
          (option) => !SimpleIllustration.supports(option.imageKey),
        )) {
          return 'One or more illustrations for this exercise are unavailable.';
        }
        break;
      case ExerciseType.translate:
        if (exercise.prompt == null || exercise.wordTiles.isEmpty) {
          return 'The translation prompt or word tiles are missing.';
        }
        break;
      case ExerciseType.wordOrder:
        if (exercise.wordTiles.isEmpty) {
          return 'The word tiles for this exercise are missing.';
        }
        break;
      case ExerciseType.dialogueComplete:
        if (exercise.options.isEmpty ||
            exercise.dialogueStructure == null ||
            !exercise.dialogueStructure!.any((line) => line['blank'] is Map)) {
          return 'The dialogue or its answer choices are missing.';
        }
        break;
    }
    return null;
  }
}

class _ExerciseUnavailable extends ConsumerWidget {
  const _ExerciseUnavailable({required this.message});

  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.error_outline,
          color: GlossaColors.redAction,
          size: 40,
        ),
        const SizedBox(height: Spacing.md),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: Spacing.md),
        GlossaButton(
          label: 'Back to Town',
          onPressed: () {
            ref.read(gameStateProvider.notifier).resetLesson();
            context.go(AppRoutes.townLoading);
          },
        ),
      ],
    ),
  );
}

class _ChoiceExercise extends ConsumerStatefulWidget {
  const _ChoiceExercise({
    super.key,
    required this.exercise,
    required this.fillBlank,
    required this.review,
    required this.onContinue,
    this.onOutcome,
  });

  final Exercise exercise;
  final bool fillBlank;
  final bool review;
  final VoidCallback onContinue;

  /// Called once for every backend-accepted outcome of this exercise.
  final Future<void> Function(bool)? onOutcome;

  @override
  ConsumerState<_ChoiceExercise> createState() => _ChoiceExerciseState();
}

class _ChoiceExerciseState extends ConsumerState<_ChoiceExercise> {
  String? _selectedId;
  String? _submissionId;
  String? _error;
  Map<String, dynamic>? _result;
  bool _checking = false;

  Future<void> _check() async {
    final selectedId = _selectedId;
    if (selectedId == null || _checking || _result != null) return;
    _submissionId ??= _createSubmissionId();
    setState(() => _checking = true);
    try {
      late final Map<String, dynamic> result;
      try {
        result = await ref
            .read(gameStateProvider.notifier)
            .submitExerciseAnswer(
              widget.exercise.id,
              submissionId: _submissionId,
              review: widget.review,
              selectedOptionId: selectedId,
            );
      } catch (_) {
        if (mounted) {
          setState(() => _error = 'Unable to check your answer.');
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _result = result;
        _error = null;
      });
      // The combat beat runs before the action unlocks, so a fast tap can
      // never skip the animation or queue a second attack.
      await widget.onOutcome?.call(result['correct'] == true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    final layout = exercise.layout ?? const <String, dynamic>{};
    final tile = layout['tile'] as Map<String, dynamic>? ?? const {};
    final sentence = layout['sentence'] as List? ?? const [];
    AnswerOption? selected;
    AnswerOption? correctOption;
    for (final option in exercise.options) {
      if (option.id == _selectedId) {
        selected = option;
      }
      if (option.id == _result?['correct_option_id']) correctOption = option;
    }

    return LessonExerciseScaffold(
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.fillBlank ? 'Fill in the blank' : 'Name the picture',
            style: GlossaTypography.headlineLarge,
          ),
          const SizedBox(height: Spacing.lg),
          if (widget.fillBlank)
            _FillBlankPrompt(
              exercise: exercise,
              tile: tile,
              sentence: sentence,
              selected: selected,
              onClear: _result == null && !_checking && _error == null
                  ? () => setState(() => _selectedId = null)
                  : null,
            )
          else
            _PicturePrompt(imageKey: exercise.imageKey),
          const SizedBox(height: Spacing.md),
          if (widget.fillBlank)
            Text('Choose an answer', style: GlossaTypography.headlineSmall),
          if (widget.fillBlank) const SizedBox(height: Spacing.sm),
          // Balanced, evenly sized answer cards: equal width and height per
          // row, wrapping to more rows on narrow screens.
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 560 ? 3 : 2;
              final rows = _partitionRows(exercise.options, columns);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Spacing.sm),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (
                              var index = 0;
                              index < row.length;
                              index++
                            ) ...[
                              if (index > 0) const SizedBox(width: Spacing.sm),
                              Expanded(
                                child: LessonAnswerCard(
                                  option: row[index],
                                  selected: row[index].id == _selectedId,
                                  ghost:
                                      widget.fillBlank &&
                                      row[index].id == _selectedId,
                                  disabled:
                                      _checking ||
                                      _result != null ||
                                      _error != null,
                                  correct:
                                      (_result?['correct'] == true &&
                                          row[index].id == _selectedId) ||
                                      _result?['correct_option_id'] ==
                                          row[index].id,
                                  wrong:
                                      _result?['correct'] == false &&
                                      row[index].id == _selectedId,
                                  onTap: () => setState(
                                    () => _selectedId =
                                        row[index].id == _selectedId
                                        ? null
                                        : row[index].id,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
      actionError: _result == null ? _error : null,
      feedback: _result == null
          ? null
          : LessonFeedbackBanner(
              correct: _result!['correct'] as bool,
              answer: widget.fillBlank && correctOption != null
                  ? {'newari': correctOption.text}
                  : _result!['correct_answer'] as Map<String, dynamic>?,
              answerNewariOnly: widget.fillBlank,
            ),
      actionButton: _result == null
          ? GlossaButton(
              label: _error == null
                  ? (widget.fillBlank ? 'Check' : 'Check answer')
                  : 'Retry check',
              loadingLabel: 'Checking...',
              isLoading: _checking,
              style: GlossaButtonStyle.primary,
              onPressed: _selectedId != null && !_checking ? _check : null,
            )
          : (widget.review && _result!['correct'] != true
                ? GlossaButton(
                    label: 'Try Again',
                    style: GlossaButtonStyle.dark,
                    onPressed: _checking
                        ? null
                        : () => setState(() {
                            _selectedId = null;
                            _submissionId = null;
                            _result = null;
                            _error = null;
                          }),
                  )
                : GlossaButton(
                    label: 'Continue',
                    style: GlossaButtonStyle.dark,
                    onPressed: _checking ? null : widget.onContinue,
                  )),
    );
  }
}

class _FillBlankPrompt extends StatelessWidget {
  const _FillBlankPrompt({
    required this.exercise,
    required this.tile,
    required this.sentence,
    required this.selected,
    required this.onClear,
  });

  final Exercise exercise;
  final Map<String, dynamic> tile;
  final List sentence;
  final AnswerOption? selected;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final imageKey = tile['image_key'] as String?;
      final isRecognition = exercise.variant == 'recognition';
      final tileCard = Container(
        constraints: const BoxConstraints(minHeight: 84),
        padding: const EdgeInsets.all(Spacing.md),
        decoration: BoxDecoration(
          color: GlossaColors.white,
          borderRadius: BorderRadius.circular(Spacing.cardRadius),
          border: Border.all(color: GlossaColors.blueNavy, width: 2),
          boxShadow: const [GlossaColors.hardCardShadow],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (SimpleIllustration.supports(imageKey))
              SimpleIllustration(
                imageKey: imageKey!,
                size: constraints.maxWidth < 360 ? 56 : 72,
              )
            else
              Text(
                tile['text'] as String? ?? '',
                textAlign: TextAlign.center,
                softWrap: true,
                style: isRecognition
                    ? GlossaTypography.devanagariMedium
                    : GlossaTypography.headlineSmall,
              ),
            if (isRecognition && tile['roman'] is String) ...[
              const SizedBox(height: 4),
              Text(
                tile['roman'] as String,
                textAlign: TextAlign.center,
                softWrap: true,
                style: GlossaTypography.bodySmall.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ),
      );
      final sentencePrompt = Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 5,
        runSpacing: 8,
        children: [
          for (final item in sentence)
            if (item is Map && item['blank'] == true)
              GestureDetector(
                onTap: onClear,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 56,
                    maxWidth: 180,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: GlossaColors.creamPale,
                    border: const Border(
                      bottom: BorderSide(
                        color: GlossaColors.blueNavy,
                        width: 2,
                      ),
                    ),
                  ),
                  child: selected == null
                      ? const Text('     ')
                      : Text(
                          selected!.text,
                          textAlign: TextAlign.center,
                          softWrap: true,
                          style: selected!.isDevanagari
                              ? GlossaTypography.devanagariSmall
                              : GlossaTypography.labelMedium,
                        ),
                ),
              )
            else if (item is Map)
              Text(
                item['text']?.toString() ?? '',
                softWrap: true,
                style: GlossaTypography.labelMedium,
              ),
        ],
      );
      if (constraints.maxWidth < 380) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            tileCard,
            const SizedBox(height: Spacing.sm),
            sentencePrompt,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(flex: 2, child: tileCard),
          const SizedBox(width: Spacing.md),
          Expanded(flex: 3, child: sentencePrompt),
        ],
      );
    },
  );
}

class _PicturePrompt extends StatelessWidget {
  const _PicturePrompt({required this.imageKey});

  final String? imageKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.clamp(120.0, 240.0).toDouble();
      return Center(
        child: SizedBox(
          width: width,
          child: AspectRatio(
            aspectRatio: 1.1,
            child: Container(
              decoration: BoxDecoration(
                color: GlossaColors.yellowPrimary,
                borderRadius: BorderRadius.circular(Spacing.cardRadius),
                border: Border.all(color: GlossaColors.blueNavy, width: 2.5),
                boxShadow: const [GlossaColors.hardCardShadow],
              ),
              child: Center(
                child: SimpleIllustration.supports(imageKey)
                    ? SimpleIllustration(
                        imageKey: imageKey!,
                        size: (width * 0.58).clamp(72.0, 128.0).toDouble(),
                      )
                    : const Text(
                        'Illustration unavailable',
                        textAlign: TextAlign.center,
                      ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _MatchWordsExercise extends ConsumerStatefulWidget {
  const _MatchWordsExercise({
    super.key,
    required this.exercise,
    required this.enemyName,
    required this.onContinue,
    this.onOutcome,
  });

  final Exercise exercise;
  final String enemyName;
  final VoidCallback onContinue;

  /// Called once for every backend-accepted pair outcome.
  final Future<void> Function(bool)? onOutcome;

  @override
  ConsumerState<_MatchWordsExercise> createState() =>
      _MatchWordsExerciseState();
}

class _MatchWordsExerciseState extends ConsumerState<_MatchWordsExercise> {
  late final List<AnswerOption> _newari;
  late final List<AnswerOption> _english;
  final Set<String> _matched = {};
  String? _selectedNewari;
  String? _selectedEnglish;
  Map<String, dynamic>? _feedback;
  String? _submissionId;
  String? _error;
  bool _wrongPair = false;
  Timer? _wrongPairTimer;
  bool _checking = false;
  bool _combatPlaying = false;
  int _pendingCombatCount = 0;

  void _attack() {
    if (_feedback != null) {
      // The forward action waits for the queued combat beat, so the lesson
      // can never advance while an attack is still playing.
      if (_combatPlaying) return;
      widget.onContinue();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Match every word before attacking!')),
    );
  }

  @override
  void initState() {
    super.initState();
    final restoredPairs =
        ref
            .read(gameStateProvider)
            .matchedPairsByExercise[widget.exercise.id] ??
        const <String, String>{};
    _matched
      ..addAll(restoredPairs.keys)
      ..addAll(restoredPairs.values);
    final shuffled = MatchWordsRandomizer.randomize(
      options: widget.exercise.options,
      random: Random(),
    );
    _newari = shuffled.devanagari;
    _english = shuffled.english;
  }

  Future<void> _checkPair() async {
    if (_selectedNewari == null ||
        _selectedEnglish == null ||
        _checking ||
        _feedback != null) {
      return;
    }
    final devanagariId = _selectedNewari!;
    final englishId = _selectedEnglish!;
    _submissionId ??= _createSubmissionId();
    setState(() => _checking = true);
    try {
      late final Map<String, dynamic> result;
      try {
        result = await ref
            .read(gameStateProvider.notifier)
            .submitExerciseAnswer(
              widget.exercise.id,
              submissionId: _submissionId,
              selectedPairs: {devanagariId: englishId},
            );
      } catch (_) {
        if (mounted) setState(() => _error = 'Unable to check this pair.');
        return;
      }
      if (!mounted) return;
      final pairs = result['matched_pairs'];
      final pairCorrect = result['pair_correct'] == true;
      setState(() {
        if (pairs is Map) {
          _matched
            ..clear()
            ..addAll(pairs.keys.whereType<String>())
            ..addAll(pairs.values.whereType<String>());
        }
        _submissionId = null;
        _error = null;
        if (result['is_final'] == true) _feedback = result;
        _wrongPair = !pairCorrect;
        if (_feedback == null && pairCorrect) {
          _selectedNewari = null;
          _selectedEnglish = null;
        }
      });
      _queueCombatOutcome(pairCorrect);
      if (!pairCorrect && result['is_final'] != true) {
        _wrongPairTimer?.cancel();
        _wrongPairTimer = Timer(const Duration(milliseconds: 1500), () {
          if (!mounted || _feedback != null) return;
          setState(() {
            _selectedNewari = null;
            _selectedEnglish = null;
            _wrongPair = false;
          });
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  /// Queues the combat beat for one accepted pair outcome.
  ///
  /// The runner serializes the animations, so this only tracks how many
  /// beats are still in flight; the Continue button stays disabled until the
  /// last one finished.
  void _queueCombatOutcome(bool correct) {
    final combat = widget.onOutcome?.call(correct) ?? Future<void>.value();
    setState(() {
      _pendingCombatCount++;
      _combatPlaying = true;
    });
    unawaited(
      combat
          .then<void>((_) {}, onError: (Object _, StackTrace _) {})
          .whenComplete(() {
            if (!mounted) return;
            setState(() {
              _pendingCombatCount = (_pendingCombatCount - 1).clamp(0, 1 << 20);
              _combatPlaying = _pendingCombatCount > 0;
            });
          }),
    );
  }

  void _selectNewari(String id) {
    if (_checking ||
        _feedback != null ||
        _error != null ||
        _wrongPair ||
        _matched.contains(id)) {
      return;
    }
    final selectedId = _selectedNewari == id ? null : id;
    setState(() => _selectedNewari = selectedId);
    if (selectedId != null && _selectedEnglish != null) {
      unawaited(_checkPair());
    }
  }

  void _selectEnglish(String id) {
    if (_checking ||
        _feedback != null ||
        _error != null ||
        _wrongPair ||
        _matched.contains(id)) {
      return;
    }
    final selectedId = _selectedEnglish == id ? null : id;
    setState(() => _selectedEnglish = selectedId);
    if (selectedId != null && _selectedNewari != null) {
      unawaited(_checkPair());
    }
  }

  @override
  void dispose() {
    _wrongPairTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mistakes = _feedback == null
        ? 0
        : (_feedback!['mistake_count'] as num?)?.toInt() ?? 0;
    return LessonExerciseScaffold(
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Match the words', style: GlossaTypography.headlineLarge),
          const SizedBox(height: Spacing.sm),
          Text(
            '${_matched.length ~/ 2} / ${_newari.length} words matched',
            style: GlossaTypography.bodySmall,
          ),
          const SizedBox(height: Spacing.lg),
          Column(
            children: List.generate(_newari.length, (index) {
              final newari = _newari[index];
              final english = _english[index];
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _MatchCard(
                        option: newari,
                        matched: _matched.contains(newari.id),
                        selected: _selectedNewari == newari.id,
                        wrong: _wrongPair && _selectedNewari == newari.id,
                        disabled:
                            _checking ||
                            _feedback != null ||
                            _error != null ||
                            _wrongPair,
                        onTap: () => _selectNewari(newari.id),
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: _MatchCard(
                        option: english,
                        matched: _matched.contains(english.id),
                        selected: _selectedEnglish == english.id,
                        wrong: _wrongPair && _selectedEnglish == english.id,
                        disabled:
                            _checking ||
                            _feedback != null ||
                            _error != null ||
                            _wrongPair,
                        onTap: () => _selectEnglish(english.id),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
          const SizedBox(height: Spacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: GlossaColors.yellowPrimary,
              borderRadius: BorderRadius.circular(Spacing.cardRadius),
              border: Border.all(color: GlossaColors.blueNavy, width: 2),
              boxShadow: kLessonCardShadow,
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.sm,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: GlossaColors.redAction,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: GlossaColors.blueNavy, width: 2),
                  ),
                  child: Text(
                    '+${widget.exercise.xp} XP',
                    style: GlossaTypography.labelSmall.copyWith(
                      color: GlossaColors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Text(
                    'Every match weakens ${widget.enemyName}.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GlossaTypography.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          if (_checking)
            const Padding(
              padding: EdgeInsets.all(Spacing.sm),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
      actionError: _error,
      feedback: _feedback == null
          ? null
          : LessonFeedbackBanner(
              correct: mistakes == 0,
              warning: mistakes > 0,
              title: mistakes == 0
                  ? 'All pairs matched!'
                  : 'All pairs matched with $mistakes '
                        'mistake${mistakes == 1 ? '' : 's'}.',
            ),
      actionButton: _error != null
          ? GlossaButton(
              label: 'Retry pair',
              style: GlossaButtonStyle.primary,
              onPressed: _submissionId == null ? null : _checkPair,
            )
          : GlossaButton(
              label: 'Attack!',
              style: GlossaButtonStyle.dark,
              onPressed: _combatPlaying ? null : _attack,
            ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({
    required this.option,
    required this.matched,
    required this.selected,
    required this.wrong,
    required this.disabled,
    required this.onTap,
  });

  final AnswerOption option;
  final bool matched;
  final bool selected;
  final bool wrong;
  final bool disabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = wrong ? GlossaColors.redAction : GlossaColors.blueNavy;
    final background = wrong
        ? GlossaColors.redAction
        : matched
        ? GlossaColors.blueDeep
        : selected
        ? GlossaColors.yellowPrimary
        : GlossaColors.white;
    final foreground = wrong
        ? GlossaColors.white
        : matched
        ? GlossaColors.yellowPrimary
        : selected
        ? GlossaColors.textDark
        : GlossaColors.blueNavy;
    return GestureDetector(
      onTap: disabled || matched ? null : onTap,
      child: AnimatedContainer(
        duration: GlossaMotion.selection,
        curve: GlossaMotion.snappy,
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 58),
        margin: const EdgeInsets.only(bottom: Spacing.sm),
        padding: const EdgeInsets.all(Spacing.sm),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(Spacing.cardRadius),
          border: Border.all(color: border, width: 2),
          boxShadow: kLessonCardShadow,
        ),
        child: Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: matched ? 18 : 2),
                child: Text(
                  option.text,
                  textAlign: TextAlign.center,
                  softWrap: true,
                  style: option.isDevanagari
                      ? GlossaTypography.devanagariSmall.copyWith(
                          color: foreground,
                        )
                      : GlossaTypography.labelMedium.copyWith(
                          color: foreground,
                        ),
                ),
              ),
              if (matched)
                Positioned(
                  right: 0,
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 18,
                    color: foreground,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WordToPictureExercise extends ConsumerStatefulWidget {
  const _WordToPictureExercise({
    super.key,
    required this.exercise,
    required this.review,
    required this.onContinue,
    this.onOutcome,
  });

  final Exercise exercise;
  final bool review;
  final VoidCallback onContinue;

  /// Called once for every backend-accepted outcome of this exercise.
  final Future<void> Function(bool)? onOutcome;

  @override
  ConsumerState<_WordToPictureExercise> createState() =>
      _WordToPictureExerciseState();
}

class _WordToPictureExerciseState
    extends ConsumerState<_WordToPictureExercise> {
  String? _selectedId;
  String? _submissionId;
  String? _error;
  Map<String, dynamic>? _feedback;
  bool _checking = false;

  Future<void> _check() async {
    final selectedId = _selectedId;
    if (selectedId == null || _checking || _feedback != null) return;
    _submissionId ??= _createSubmissionId();
    setState(() => _checking = true);
    try {
      late final Map<String, dynamic> result;
      try {
        result = await ref
            .read(gameStateProvider.notifier)
            .submitExerciseAnswer(
              widget.exercise.id,
              submissionId: _submissionId,
              review: widget.review,
              selectedOptionId: selectedId,
            );
      } catch (_) {
        if (mounted) {
          setState(() => _error = 'Unable to check your answer.');
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _feedback = result;
        _error = null;
      });
      await widget.onOutcome?.call(result['correct'] == true);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    return LessonExerciseScaffold(
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pick the picture', style: GlossaTypography.headlineLarge),
          const SizedBox(height: Spacing.lg),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: BoxDecoration(
              color: GlossaColors.blueNavy,
              borderRadius: BorderRadius.circular(Spacing.cardRadius),
            ),
            child: Column(
              children: [
                Text(
                  exercise.newariScript ?? exercise.prompt ?? '',
                  textAlign: TextAlign.center,
                  style: GlossaTypography.devanagariLarge.copyWith(
                    color: GlossaColors.yellowPrimary,
                  ),
                ),
                if (exercise.romanization != null)
                  Text(
                    exercise.romanization!,
                    style: GlossaTypography.bodySmall.copyWith(
                      color: GlossaColors.white,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.lg),
          // Balanced, evenly sized picture cards with auto-sizing rows so
          // nothing clips at large text scales.
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 560 ? 3 : 2;
              final rows = _partitionRows(exercise.options, columns);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final row in rows)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Spacing.sm),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final option in row)
                              Expanded(
                                child: LessonAnswerCard(
                                  option: option,
                                  selected: option.id == _selectedId,
                                  correct:
                                      (option.id == _selectedId &&
                                          _feedback?['correct'] == true) ||
                                      _feedback?['correct_option_id'] ==
                                          option.id,
                                  wrong:
                                      option.id == _selectedId &&
                                      _feedback?['correct'] == false,
                                  disabled:
                                      _feedback != null ||
                                      _checking ||
                                      _error != null,
                                  onTap: () => setState(
                                    () => _selectedId = option.id == _selectedId
                                        ? null
                                        : option.id,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
      actionError: _feedback == null ? _error : null,
      feedback: _feedback == null
          ? null
          : LessonFeedbackBanner(
              correct: _feedback!['correct'] as bool,
              answer: _feedback!['correct_answer'] as Map<String, dynamic>?,
            ),
      actionButton: _feedback == null
          ? GlossaButton(
              label: _error == null ? 'Check answer' : 'Retry check',
              loadingLabel: 'Checking...',
              isLoading: _checking,
              style: GlossaButtonStyle.primary,
              onPressed: _selectedId != null && !_checking ? _check : null,
            )
          : (widget.review && _feedback!['correct'] != true
                ? GlossaButton(
                    label: 'Try Again',
                    style: GlossaButtonStyle.dark,
                    onPressed: _checking
                        ? null
                        : () => setState(() {
                            _selectedId = null;
                            _submissionId = null;
                            _feedback = null;
                            _error = null;
                          }),
                  )
                : GlossaButton(
                    label: 'Continue',
                    style: GlossaButtonStyle.dark,
                    onPressed: _checking ? null : widget.onContinue,
                  )),
    );
  }
}
