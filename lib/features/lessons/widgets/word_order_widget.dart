import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:glossa_app/app/theme/glossa_colors.dart';
import 'package:glossa_app/app/theme/glossa_typography.dart';
import 'package:glossa_app/core/constants/spacing.dart';
import 'package:glossa_app/core/widgets/glossa_button.dart';
import 'package:glossa_app/core/widgets/xp_tip_banner.dart';
import 'package:glossa_app/features/lessons/widgets/lesson_battle.dart';
import 'package:glossa_app/shared/models/course_models.dart';
import 'package:glossa_app/shared/providers/game_state_provider.dart';

/// WordOrder exercise: scrambled Newari word tiles → ordered sentence.
///
/// Shows scrambled Newari word tiles with romanization. The learner taps
/// tiles to build the ordered sentence, then submits for validation.
/// Repeated words use distinct tile instances.
class WordOrderContent extends ConsumerStatefulWidget {
  final Exercise exercise;
  final VoidCallback onComplete;

  /// True while the learner corrects an earlier mistake.
  final bool review;

  /// Called once for every backend-accepted outcome of this exercise.
  final Future<void> Function(bool)? onOutcome;

  const WordOrderContent({
    super.key,
    required this.exercise,
    required this.onComplete,
    this.review = false,
    this.onOutcome,
  });

  @override
  ConsumerState<WordOrderContent> createState() => _WordOrderState();
}

class _WordOrderState extends ConsumerState<WordOrderContent> {
  final List<String> _orderedTileIds = [];
  final Set<String> _selectedIdSet = {};
  String? _submissionId;
  bool _submitted = false;
  bool _isChecking = false;
  bool? _isCorrect;

  Exercise get exercise => widget.exercise;
  VoidCallback get onComplete => widget.onComplete;

  List<AnswerOption> get _availableTiles => exercise.wordTiles;
  List<AnswerOption> get _orderedTiles =>
      _availableTiles.where((t) => _selectedIdSet.contains(t.id)).toList();

  void _addTile(String tileId) {
    if (_submitted || _isChecking) return;
    if (_selectedIdSet.contains(tileId)) return;
    setState(() {
      _selectedIdSet.add(tileId);
      _orderedTileIds.add(tileId);
      // A new sentence is a new submission; the old id stays reserved for
      // the answer it was already used for.
      _submissionId = null;
    });
  }

  void _removeTile(String tileId) {
    if (_submitted || _isChecking) return;
    setState(() {
      _selectedIdSet.remove(tileId);
      _orderedTileIds.remove(tileId);
      _submissionId = null;
    });
  }

  void _reset() {
    setState(() {
      _orderedTileIds.clear();
      _selectedIdSet.clear();
      _submissionId = null;
      _submitted = false;
      _isCorrect = null;
    });
  }

  Future<void> _submit() async {
    if (_orderedTileIds.isEmpty || _isChecking) return;
    setState(() => _isChecking = true);
    _submissionId ??= DateTime.now().microsecondsSinceEpoch.toString();

    bool correct;
    try {
      final result = await ref
          .read(gameStateProvider.notifier)
          .submitExerciseAnswer(
            exercise.id,
            submissionId: _submissionId,
            review: widget.review,
            selectedTileIds: List.from(_orderedTileIds),
          );
      correct = result['correct'] == true;
      if (!mounted) return;
      setState(() {
        _submitted = true;
        _isCorrect = correct;
      });
      // The combat beat runs before the lesson advances, so a fast tap can
      // never skip the animation or queue a second attack.
      await widget.onOutcome?.call(correct);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
      return;
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }

    if (!correct) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (!mounted) return;
        setState(() {
          _orderedTileIds.clear();
          _selectedIdSet.clear();
          _submissionId = null;
          _submitted = false;
          _isCorrect = null;
        });
      });
    } else {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) onComplete();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(exercise.instruction, style: GlossaTypography.headlineLarge),
          const SizedBox(height: Spacing.md),

          // Available (scrambled) tiles
          Text(
            'Scrambled tiles — tap to add to sentence',
            style: GlossaTypography.headlineSmall,
          ),
          const SizedBox(height: Spacing.md),
          Wrap(
            spacing: Spacing.md,
            runSpacing: Spacing.md,
            children: _availableTiles.map((tile) {
              final alreadySelected = _selectedIdSet.contains(tile.id);
              return LessonAnswerCard(
                option: tile,
                selected: alreadySelected,
                correct: _submitted && _isCorrect == true && alreadySelected,
                wrong: _submitted && _isCorrect == false && alreadySelected,
                disabled: _submitted || alreadySelected || _isChecking,
                onTap: () => _addTile(tile.id),
              );
            }).toList(),
          ),
          const SizedBox(height: Spacing.xxl),

          // Ordered sentence area
          Text('Your sentence', style: GlossaTypography.headlineSmall),
          const SizedBox(height: Spacing.md),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: BoxDecoration(
              color: GlossaColors.creamPale,
              borderRadius: BorderRadius.circular(Spacing.cardRadius),
              border: Border.all(color: GlossaColors.blueNavy, width: 2),
              boxShadow: const [GlossaColors.hardCardShadow],
            ),
            child: _orderedTiles.isEmpty
                ? Center(
                    child: Text(
                      'Tap tiles above to build the sentence',
                      style: GlossaTypography.bodySmall.copyWith(
                        color: GlossaColors.textSubtle,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  )
                : Wrap(
                    spacing: Spacing.md,
                    runSpacing: Spacing.md,
                    children: _orderedTiles.asMap().entries.map((entry) {
                      final idx = entry.key + 1;
                      final tile = entry.value;
                      return Chip(
                        label: Text(
                          '$idx. ${tile.text}',
                          style: tile.isDevanagari
                              ? GlossaTypography.devanagariSmall.copyWith(
                                  fontSize: 14,
                                )
                              : GlossaTypography.labelMedium,
                        ),
                        deleteIcon: const Icon(Icons.close, size: 18),
                        onDeleted: () => _removeTile(tile.id),
                        backgroundColor: GlossaColors.white,
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: Spacing.xl),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: GlossaButton(
                  label: 'Reset',
                  style: GlossaButtonStyle.secondary,
                  onPressed: _submitted || _isChecking ? null : _reset,
                ),
              ),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: GlossaButton(
                  label: 'Check answer',
                  loadingLabel: 'Checking...',
                  style: GlossaButtonStyle.primary,
                  onPressed:
                      _orderedTileIds.isNotEmpty && !_submitted && !_isChecking
                      ? _submit
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.lg),
          if (_submitted && _isCorrect == true) ...[
            const XpTipBanner(tip: 'Correct sentence order!'),
          ],
        ],
      ),
    );
  }
}
