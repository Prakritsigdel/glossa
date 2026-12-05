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

/// Multi-blank English dialogue completed with words from the Newari curriculum.
class DialogueCompleteContent extends ConsumerStatefulWidget {
  final Exercise exercise;
  final VoidCallback onComplete;
  final bool review;

  /// Called once for every backend-accepted outcome of this exercise.
  final Future<void> Function(bool)? onOutcome;

  const DialogueCompleteContent({
    super.key,
    required this.exercise,
    required this.onComplete,
    this.review = false,
    this.onOutcome,
  });

  @override
  ConsumerState<DialogueCompleteContent> createState() =>
      _DialogueCompleteContentState();
}

class _DialogueCompleteContentState
    extends ConsumerState<DialogueCompleteContent> {
  final Map<String, String> _selected = {};
  Map<String, dynamic>? _result;
  bool _checking = false;
  String? _error;

  List<Map<String, dynamic>> get _dialogue {
    var blankCount = 0;
    return (widget.exercise.dialogueStructure ?? const []).takeWhile((line) {
      if (line['blank'] is Map) {
        blankCount++;
        return blankCount <= 1;
      }
      return blankCount < 1;
    }).toList();
  }

  List<Map<String, dynamic>> get _blanks => _dialogue
      .where((line) => line['blank'] is Map)
      .map((line) => Map<String, dynamic>.from(line['blank'] as Map))
      .toList();

  void _selectOption(String optionId) {
    if (_result != null || _checking) return;
    setState(() {
      final blankId = _blanks.first['id'].toString();
      if (_selected[blankId] == optionId) {
        _selected.remove(blankId);
        return;
      }
      _selected[blankId] = optionId;
    });
  }

  Future<void> _submit() async {
    if (_checking || _selected.length != _blanks.length) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(gameStateProvider.notifier)
          .submitExerciseAnswer(
            widget.exercise.id,
            review: widget.review,
            selectedDialogueAnswers: Map<String, String>.from(_selected),
          );
      if (!mounted) return;
      setState(() => _result = result);
      // The combat beat runs before the lesson advances, so a fast tap can
      // never skip the animation or queue a second attack.
      await widget.onOutcome?.call(result['correct'] == true);
      if (result['correct'] == true) {
        Future.delayed(const Duration(milliseconds: 700), () {
          if (mounted) widget.onComplete();
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to check your answers.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  AnswerOption? _findOption(String? id) {
    if (id == null) return null;
    for (final option in widget.exercise.options) {
      if (option.id == id) return option;
    }
    return null;
  }

  Widget _buildLine(Map<String, dynamic> line, int blankNumber) {
    final blank = line['blank'] is Map
        ? Map<String, dynamic>.from(line['blank'] as Map)
        : null;
    final blankId = blank?['id']?.toString();
    final selectedOption = blank == null
        ? null
        : _findOption(_selected[blankId]);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: Spacing.md),
      padding: const EdgeInsets.all(Spacing.md),
      decoration: BoxDecoration(
        color: GlossaColors.white,
        borderRadius: BorderRadius.circular(Spacing.cardRadius),
        border: Border.all(color: GlossaColors.blueNavy, width: 2),
        boxShadow: kLessonCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            line['speaker']?.toString().toUpperCase() ?? '',
            style: GlossaTypography.labelSmall.copyWith(
              color: GlossaColors.blueNavy,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: Spacing.xs),
          if (blank == null)
            Text(
              line['text']?.toString() ?? '',
              style: GlossaTypography.bodyLarge,
            )
          else ...[
            const SizedBox(height: Spacing.xs),
            SizedBox(
              width: 240,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 40,
                    child: Center(
                      child: selectedOption == null
                          ? Text(
                              '',
                              style: GlossaTypography.devanagariMedium.copyWith(
                                color: GlossaColors.textSubtle,
                                letterSpacing: 2,
                              ),
                            )
                          : Text(
                              selectedOption.text,
                              textAlign: TextAlign.center,
                              style: GlossaTypography.devanagariMedium,
                            ),
                    ),
                  ),
                  Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: GlossaColors.blueNavy,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOptions() {
    final correctAnswers =
        _result?['correct_dialogue_answers'] as Map? ?? const {};
    final correctIds = correctAnswers.values.map((id) => id.toString()).toSet();
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        final options = widget.exercise.options;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var start = 0; start < options.length; start += columns)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.sm),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (
                        var index = start;
                        index < start + columns && index < options.length;
                        index++
                      ) ...[
                        if (index > start) const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: LessonAnswerCard(
                            option: options[index],
                            selected:
                                _selected.containsValue(options[index].id) &&
                                _result == null,
                            correct:
                                _result != null &&
                                correctIds.contains(options[index].id),
                            wrong:
                                _result?['correct'] == false &&
                                _selected.containsValue(options[index].id) &&
                                !correctIds.contains(options[index].id),
                            disabled: _result != null || _checking,
                            showBadge: true,
                            showRomanization: false,
                            showMeaning: false,
                            onTap: () => _selectOption(options[index].id),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return LessonExerciseScaffold(
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.exercise.instruction,
            style: GlossaTypography.headlineLarge,
          ),
          const SizedBox(height: Spacing.md),
          ..._dialogue.asMap().entries.map((entry) {
            final blankNumber =
                _blanks.indexWhere(
                  (blank) => blank['id'] == entry.value['blank']?['id'],
                ) +
                1;
            return _buildLine(entry.value, blankNumber);
          }),
          const SizedBox(height: Spacing.sm),
          Text(
            'How will the hero respond?',
            style: GlossaTypography.headlineSmall,
          ),
          const SizedBox(height: Spacing.md),
          _buildOptions(),
        ],
      ),
      actionError: _result == null ? _error : null,
      feedback: _result?['correct'] == true
          ? const XpTipBanner(tip: 'Great response!')
          : _result?['correct'] == false
          ? const LessonFeedbackBanner(
              correct: false,
              title: 'Check the highlighted answers',
            )
          : null,
      actionButton: GlossaButton(
        label: _result == null
            ? 'Check answers'
            : widget.review && _result!['correct'] == false
            ? 'Try Again'
            : 'Continue',
        loadingLabel: 'Checking...',
        isLoading: _checking,
        style: _result == null
            ? GlossaButtonStyle.primary
            : GlossaButtonStyle.dark,
        onPressed: _result == null
            ? (_selected.length == _blanks.length && !_checking
                  ? _submit
                  : null)
            : _result!['correct'] == false && widget.review
            ? () => setState(() {
                _selected.clear();
                _result = null;
                _error = null;
              })
            : widget.onComplete,
      ),
    );
  }
}
