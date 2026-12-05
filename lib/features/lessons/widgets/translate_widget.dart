import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/motion/glossa_motion.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_battle.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_enemy.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

/// Translate exercise: English → Newari word tiles.
///
/// Shows an English prompt and a set of Newari word tiles. The learner
/// selects tiles in order to build the Newari translation. Repeated words
/// use distinct tile instances; unused distractor tiles may remain
/// unselected.
class TranslateContent extends ConsumerStatefulWidget {
  final Exercise exercise;
  final VoidCallback onComplete;
  final bool review;

  /// Called once for every backend-accepted outcome of this exercise.
  final Future<void> Function(bool)? onOutcome;

  const TranslateContent({
    super.key,
    required this.exercise,
    required this.onComplete,
    this.review = false,
    this.onOutcome,
  });

  @override
  ConsumerState<TranslateContent> createState() => _TranslateContentState();
}

class _TranslateContentState extends ConsumerState<TranslateContent> {
  final List<String> _selectedTileIds = [];
  final Set<String> _selectedTileIdSet = {};
  String? _submissionId;
  bool _submitted = false;
  bool _isChecking = false;
  bool? _isCorrect;
  Map<String, dynamic>? _result;

  Exercise get exercise => widget.exercise;
  VoidCallback get onComplete => widget.onComplete;
  bool get review => widget.review;

  List<AnswerOption> get _availableTiles => exercise.wordTiles;

  void _toggleTile(String tileId) {
    if (_submitted || _isChecking) return;
    setState(() {
      if (_selectedTileIdSet.contains(tileId)) {
        _selectedTileIdSet.remove(tileId);
        _selectedTileIds.remove(tileId);
      } else {
        _selectedTileIdSet.add(tileId);
        _selectedTileIds.add(tileId);
      }
    });
  }

  void _handleAttack() {
    if (_submitted || _isChecking) return;
    if (_selectedTileIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a word before attacking.')),
      );
      return;
    }
    _submit();
  }

  Future<void> _submit() async {
    if (_selectedTileIds.isEmpty || _isChecking) return;
    setState(() => _isChecking = true);
    _submissionId ??= DateTime.now().microsecondsSinceEpoch.toString();

    Map<String, dynamic> result;
    try {
      result = await ref
          .read(gameStateProvider.notifier)
          .submitExerciseAnswer(
            exercise.id,
            submissionId: _submissionId,
            review: review,
            selectedTileIds: List.from(_selectedTileIds),
          );
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _isCorrect = result['correct'] == true;
        _result = result;
      });
      // The combat beat runs before the action unlocks, so a fast tap can
      // never skip the animation or queue a second attack.
      await widget.onOutcome?.call(result['correct'] == true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
      return;
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  void _tryReviewAgain() {
    setState(() {
      _selectedTileIds.clear();
      _selectedTileIdSet.clear();
      _submissionId = null;
      _submitted = false;
      _isCorrect = null;
      _result = null;
    });
  }

  void _handleAction() {
    if (!_submitted) {
      _handleAttack();
    } else if (review && _isCorrect != true) {
      _tryReviewAgain();
    } else {
      onComplete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = ref.watch(gameStateProvider);
    final lesson = ref.watch(activeLessonProvider);
    final enemy = LessonEnemy.forLesson(
      game.activeLessonId,
      isCheckpoint: lesson?.isCheckpoint ?? false,
      isCapstone: lesson?.isCapstone ?? false,
    );
    final correct = _submitted && _isCorrect == true;
    return LessonExerciseScaffold(
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Translate the word', style: GlossaTypography.headlineLarge),
          const SizedBox(height: Spacing.md),

          // English prompt
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: BoxDecoration(
              color: GlossaColors.creamPale,
              borderRadius: BorderRadius.circular(Spacing.cardRadius),
              border: Border.all(color: GlossaColors.blueNavy, width: 2),
              boxShadow: const [GlossaColors.hardCardShadow],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Translate to Newari', style: GlossaTypography.bodySmall),
                const SizedBox(height: Spacing.sm),
                Text(
                  exercise.prompt ?? '',
                  style: GlossaTypography.headlineMedium,
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.xxl),

          // Newari word tiles
          Text(
            'What will the hero choose?',
            style: GlossaTypography.headlineSmall,
          ),
          const SizedBox(height: Spacing.md),
          Wrap(
            spacing: Spacing.md,
            runSpacing: Spacing.md,
            children: _availableTiles.map((tile) {
              final isSelected = _selectedTileIdSet.contains(tile.id);

              final wrong = _submitted && _isCorrect == false && isSelected;
              final matched = correct && isSelected;
              final bg = wrong
                  ? GlossaColors.redAction
                  : matched
                  ? GlossaColors.blueDeep
                  : isSelected
                  ? GlossaColors.yellowPrimary
                  : GlossaColors.white;
              final foreground = wrong
                  ? GlossaColors.white
                  : matched
                  ? GlossaColors.yellowPrimary
                  : GlossaColors.textDark;
              final border = wrong
                  ? GlossaColors.redAction
                  : GlossaColors.blueNavy;

              return GestureDetector(
                onTap: () => _toggleTile(tile.id),
                child: AnimatedContainer(
                  duration: GlossaMotion.selection,
                  curve: GlossaMotion.snappy,
                  constraints: const BoxConstraints(
                    minWidth: 96,
                    minHeight: 68,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(Spacing.cardRadius),
                    border: Border.all(color: border, width: 2.5),
                    boxShadow: const [GlossaColors.hardCardShadow],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: matched ? 24 : 0,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              tile.text,
                              style: tile.isDevanagari
                                  ? GlossaTypography.devanagariMedium.copyWith(
                                      fontSize: 20,
                                      color: foreground,
                                    )
                                  : GlossaTypography.headlineSmall.copyWith(
                                      color: foreground,
                                    ),
                            ),
                          ],
                        ),
                      ),
                      if (matched)
                        const Positioned(
                          right: Spacing.xs,
                          child: Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: GlossaColors.yellowPrimary,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: Spacing.xl),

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
                    '+${exercise.xp} XP',
                    style: GlossaTypography.labelSmall.copyWith(
                      color: GlossaColors.white,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Expanded(
                  child: Text(
                    'Every answer weakens ${enemy?.name ?? 'the enemy'}.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GlossaTypography.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      feedback: _submitted
          ? LessonFeedbackBanner(
              correct: _isCorrect == true,
              title: _isCorrect == true
                  ? 'Correct!'
                  : review
                  ? 'Try another answer'
                  : 'The correct answer:',
              answer: _isCorrect == false
                  ? (_result?['correct_answer'] as Map<String, dynamic>?)
                  : null,
              answerNewariOnly: true,
            )
          : null,
      actionButton: GlossaButton(
        label: !_submitted
            ? 'Attack!'
            : review && _isCorrect != true
            ? 'Try Again'
            : 'Continue',
        loadingLabel: 'Checking...',
        style: GlossaButtonStyle.dark,
        onPressed: _handleAction,
        isLoading: _isChecking,
      ),
    );
  }
}
