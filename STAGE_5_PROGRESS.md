# Stage 5 — Visual Polish, Performance and Application Refinement

Working branch: `feature/visual-polish-performance`
Stable baseline: `b661ce3`
Previous completed stage: Stage 4
Status: implementation and verification complete; awaiting user
physical-device acceptance.

## Baseline checks

- Verified current branch: `feature/visual-polish-performance`.
- Verified HEAD: `b661ce300c5fef76c29369eca9a68a571eee4706`.
- Working tree at start: clean apart from preserved untracked artwork, ZIP,
  tools and temporary animation harnesses.
- Read `STAGE_4_PROGRESS.md`; Stage 4 was physically approved by the user,
  including both victory presentations and the female Speaker static fallback.

## Phase A — Baseline inspection and issue identification

Status: in progress.

Files and areas to inspect:

- `lib/core/animation/sprite_sheet_player.dart`
- `lib/features/lessons/widgets/combat_animation_registry.dart`
- `lib/features/lessons/widgets/combat_choreography.dart`
- `lib/features/lessons/widgets/battle_combat.dart`
- `lib/features/lessons/widgets/battle_effects.dart`
- `lib/features/lessons/widgets/lesson_battle.dart`
- `lib/features/lessons/screens/lesson_runner_screen.dart`
- `lib/features/lessons/widgets/victory_asset_registry.dart`
- `lib/features/progression/widgets/victory_celebration.dart`
- `lib/features/progression/screens/level_up_screen.dart`
- `lib/features/progression/screens/hero_upgrade_screen.dart`
- `lib/features/town/screens/town_screen.dart`
- `lib/features/profile/screens/profile_screen.dart`
- shared theme, buttons, cards and typography

## Phase A findings

Baseline verification:

- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: 432/432 passed.

Evidence-backed findings:

1. **High — duplicate broad provider subscriptions in exercise widgets.**
   - `lib/features/lessons/screens/lesson_runner_screen.dart:1204` and
     `lib/features/lessons/widgets/translate_widget.dart:136` call
     `ref.watch(gameStateProvider)` and `ref.watch(activeLessonProvider)` only
     to derive an enemy name for one explanatory sentence.
   - `activeLessonProvider` depends on `townMapProvider`, so each exercise
     widget subscribed to a derived provider outside its display needs.
     Riverpod dedupes the underlying request, so this was a rebuild-scope issue,
     not proof of duplicate network calls.
   - Whole `GameState` changes on every answer, submission and review update,
     rebuilding these widgets more often than their displayed data changes.
   - Proposed correction: pass the already-derived enemy name from
     `LessonRunnerScreen` into `_MatchWordsExercise` and `TranslateContent`,
     and remove those child provider watches.

2. **Medium — hero upgrade Continue has no duplicate-navigation guard.**
   - `lib/features/progression/screens/hero_upgrade_screen.dart:16` calls
     `resetLesson()` and `context.go()` directly.
   - Other transition screens use an `_navigating` guard; this one does not.
   - Proposed correction: convert the screen to a stateful widget with a
     one-shot navigation flag.

3. **Low — verification gap at 360 × 640.**
   - Existing Stage 4 responsive tests cover 320 × 568 and 360 × 900,
     not 360 × 640.
   - Proposed correction: add a narrow Stage 5 widget test at 360 × 640 for
     the victory overlay and compact results.

No evidence was found of incorrect sprite scaling, ground misalignment,
duplicate impact effects, repeated HP deductions, unbounded timers or leaked
controllers in the combat engine. The existing sprite-sheet cache, preload
timeout, completer release and animation-controller disposal are already
bounded and were left unchanged.

## Phase B — Combat animation refinement

Status: reviewed; no demonstrated defect requiring correction.

Inspected:

- `_BattleMetrics.from()` geometry and ground-line placement.
- Hero/enemy idle, attack and hurt box sizing.
- Melee approach and return curves.
- Ranged projectile origin and impact alignment.
- Impact effect placement and HP synchronization.
- Static fallback rendering and defeat animations.
- Existing combat tests covering one-shot effects and impact counts.

The approved combat choreography and assets were preserved unchanged.

## Phase C — UI and visual consistency

Status: reviewed; no visual redesign applied.

Inspected lesson HUD, exercise cards, feedback/action controls, compact results,
level-up/hero evolution screens, town map and profile presentation. Existing
Stage 3.5/Stage 4 layout and color/typography system were preserved. The only
UI-adjacent correction was passing enemy name data explicitly so exercise copy
remains correct after the provider-scope reduction.

## Phase D — Performance and lifecycle optimization

Status: complete for the demonstrated issue.

Corrections:

- `LessonRunnerScreen` now derives the enemy once per build and passes
  `enemyName` to `_MatchWordsExercise` and `TranslateContent`.
- `_MatchWordsExercise.build` no longer watches `gameStateProvider` or
  `activeLessonProvider`.
- `TranslateContent.build` no longer watches `gameStateProvider` or
  `activeLessonProvider`; its unused `lesson_enemy` import was removed.

This narrows rebuild scope during answers, submissions and review updates.
No FPS, memory or startup improvement is claimed; no profiling was run.

## Phase E — Responsiveness and reliability

Status: complete for the demonstrated issue.

Corrections:

- `HeroUpgradeScreen` is now stateful with a one-shot `_navigating` guard, so
  rapid Continue taps cannot trigger repeated reset/navigation.
- Added Stage 5 coverage at 360 × 640 for both match/translate exercise enemy
  copy and the victory overlay (normal and reduced motion).

Backend authority, rewards, curriculum and progression rules were unchanged.

## Phase F — Regression testing and final verification

Status: complete.

Focused and final results:

- `flutter test --no-pub test/stage5_visual_performance_test.dart`: 3/3 passed.
- `flutter test --no-pub test/stage4_victory_celebrations_test.dart
  test/lesson_battle_animation_test.dart`: 39/39 passed.
- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: 435/435 passed.

Backend tests were not rerun because backend behavior, schemas and progression
rules were not changed by Stage 5.

## Files modified during Stage 5

- `lib/features/lessons/screens/lesson_runner_screen.dart`
- `lib/features/lessons/widgets/translate_widget.dart`
- `lib/features/progression/screens/hero_upgrade_screen.dart`
- `test/stage5_visual_performance_test.dart` (new)
- `STAGE_5_PROGRESS.md` (new)

No animation assets, curriculum content, backend rules or staged files were
changed.

## Test results

Baseline:

- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: 432/432 passed.

After corrections:

- `flutter test --no-pub test/stage5_visual_performance_test.dart`: 3/3 passed.
- `flutter test --no-pub test/stage4_victory_celebrations_test.dart
  test/lesson_battle_animation_test.dart`: 39/39 passed.
- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: 435/435 passed.

## Remaining limitations

- No physical-device profiling was performed; performance claims are limited
  to code-level rebuild-scope changes.
- No Stage 5 physical-device testing has been performed or approved yet.

## Final physical-device acceptance

Owner physical-device acceptance: APPROVED

The owner completed physical Android testing and approved Stage 5. Earlier pending device-testing notes are superseded by this acceptance. No measured FPS, memory or startup profiling is claimed.
