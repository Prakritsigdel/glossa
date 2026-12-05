import 'package:glossa_app/shared/providers/game_state_provider.dart';

/// Presentation-only milestone labels derived from committed attempt data.
///
/// The backend does not expose an achievement unlock collection. These labels
/// therefore never invent a persistent award; they celebrate facts already
/// returned by the authoritative attempt/profile contract.
List<String> lessonMilestones(GameState gs, {required bool isCheckpoint}) {
  final milestones = <String>[];
  // The backend counts review-corrected mistakes in `correct_answers`, so an
  // authoritative first-attempt perfect run also requires zero corrections.
  if (gs.lastTotalQuestions > 0 &&
      gs.lastCorrectAnswers >= gs.lastTotalQuestions &&
      gs.lastMistakesCorrected == 0) {
    milestones.add('Perfect run');
  }
  if (gs.lastLevelUp) milestones.add('Level up');
  if (gs.lastStatGains.isNotEmpty) milestones.add('Stats up');
  if (gs.lastNewVocabulary.isNotEmpty) {
    milestones.add('New words: ${gs.lastNewVocabulary.length}');
  }
  if (gs.lastMistakesCorrected > 0) {
    milestones.add('Mistakes fixed: ${gs.lastMistakesCorrected}');
  }
  if (isCheckpoint && gs.lastPassed) milestones.add('Checkpoint cleared');
  if (gs.user.streak > 1) milestones.add('Streak day ${gs.user.streak}');
  return milestones;
}
