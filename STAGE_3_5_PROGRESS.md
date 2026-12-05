# Stage 3.5 — Collaborative UI + Combat Animation Harmonization

Merge in progress on `feature/ui-animation-integration`:
OURS `31af97b` (Stage 2/3 combat) · THEIRS `8f8ff4d` (collaborator UI) · base `4d5f793`.
Merge stays **uncommitted** for user approval.

## Phase A — Inspection (done)

- `git status`: exactly 3 unresolved paths (`lesson_runner_screen.dart`,
  `lesson_battle.dart`, `lesson_enemy.dart`); 19 incoming paths staged.
- Both sides read via `git show 31af97b:<path>` / `git show 8f8ff4d:<path>`.
- Curriculum (incoming `newari_lessons_content.json`): **25 lessons, 175 exercises**
  (matchWords 50, fillBlank 50, translate 25, dialogueComplete 50); checkpoints
  L05/L10/L15/L20/L25; `wordOrder` supported by app+backend but currently 0 lessons.
  Previous baseline was 25 lessons / 123 exercises.
- Reward policy: incoming `progression.py` grants half XP (rounded up) for a
  mistake corrected in review; checkpoint pass threshold 0.8; replay multiplier
  0.25; level curve `100 + 25*(n-1)`. No product-level change made.

## Phase B — Conflict resolution (done)

- `lesson_enemy.dart`: collaborator lesson→enemy mapping (matches the restructured
  curriculum: lessons 1+2 of each unit share an enemy) **plus** OURS' stable
  `id` field so the combat registry resolves clips without name matching.
- `lesson_battle.dart`: collaborator UI kept (LessonBattleHud rounded battlefield,
  sky/clouds/ground, name pills, VS, answer cards, feedback banner, exercise
  scaffold). The collaborator's *static* `LessonBattleArena` is removed — the
  registry-driven combat arena in `battle_combat.dart` is the single battlefield.
- `lesson_runner_screen.dart`: collaborator exercise flow (translate / wordOrder /
  dialogueComplete, abandon-run, new match layout) + OURS' serialized combat
  lifecycle (`_combatQueue`, acceptance-time authoritative counts, combat-gated
  Continue).
- `git diff --name-only --diff-filter=U` → empty (0 unresolved conflicts).

## Phase C — Combat integration (done)

- `battle_combat.dart`: arena gained `showBackdrop`, `showStatusRow` and
  `groundLineFactor` so it can be hosted inside the collaborator's battlefield
  container (transparent stage, ground line aligned to the HUD ground band).
- `lesson_battle.dart`: `LessonBattleHud.battlefield` hosts the combat arena;
  static hero/enemy portraits are not drawn twice; VS decoration sits below the
  combat layer so effects are never obstructed; compact enemy HP chip added.
- Step/review counter is an overlay chip in the free top-left sky corner, so the
  HUD adds **zero** vertical space (a separate row broke the 360×720 lesson layout).
- Battle height is viewport-aware: `maxArenaHeight = (viewportHeight * 0.36).clamp(148, 260)`,
  width-limited 3:2 shape, centered → no overflow on 320×568 / 360×640.
- Combat triggers only from an accepted gameplay outcome (all 7 exercise types
  wired through `onOutcome` → `_handleBattleOutcome` → serialized `_combatQueue`),
  one attack per accepted outcome; matching keeps Continue gated while combat plays.

## Phase D — Backend / curriculum / progression (done)

- Backend suite (isolated SQLite in-memory): **102 passed, 14 skipped, 1 warning**.
- 9 base-era test expectations were stale against the collaborator's curriculum.
  They were adapted (no assertion weakened):
  - active type set is now `{matchWords, fillBlank, translate, dialogueComplete}`;
  - negative curriculum cases target translate (unknown tile) and dialogueComplete
    (invalid blank count) instead of the retired `pictureToWord`;
  - `translate` is an active tile format again while `wordOrder` stays retired;
  - answer helpers are type-aware (`selected_option_id` / `selected_tile_ids` /
    `selected_dialogue_answers`) and wrong-answer variants stay schema-valid;
  - matching mistakes are corrected inside the lesson → they never earn review XP
    and stay wrong in the first-attempt score;
  - the review queue is resumable through `GET /lessons/{id}/runs/{run_id}/review-queue`.
- New regressions added: `test_tile_and_dialogue_answers_are_idempotent_per_submission_id`,
  `test_start_replaces_an_unfinished_run_and_keeps_a_reviewed_one`.
- Isolated Postgres verification DB `glossa_migration_verify_stage35` (disposable):
  `alembic upgrade head` → exit 0; `python seed.py` → 5 units / 25 lessons /
  175 exercises / 70 words / 322 XP; concurrency suite → **11 passed + 3 subtests**.
- **Dev DB state (read-only inspection, not changed):** `glossa_dev` still holds the
  previous curriculum generation (123 exercises, `content_data.exercise_count = 5`,
  one untouched `new_en` legacy unit) because the running dev API image predates
  the merged backend (container still has the base-era `main.py` /
  `curriculum_blueprint.py`). Rebuilding/restarting the dev stack runs
  `alembic upgrade head && python seed.py`, which performs the **non-destructive**
  sync: active lessons/exercises are upserted in place, 52 missing exercises are
  added, learner accounts, XP, completions and submissions are preserved, and the
  legacy unit is left alone. No DB deletion, account reset or volume removal was
  performed; the sync was **not** applied to the dev DB pending approval.
- Reward-policy compatibility (documented, unchanged): review-corrected mistake =
  `ceil(xp/2)`; checkpoint threshold 0.8; replay multiplier 0.25; level curve
  `100 + 25*(n-1)`; hero class progression Traveler → Speaker → Guardian → Master.
  `earned_xp` vs `credited_xp` are both surfaced by the backend, the Dart models and
  the completion screen.
- Partial-run policy (collaborator, documented): starting a lesson again discards
  partial runs; only a run whose exercises and corrections are all complete is kept
  for the completion request after an app restart. The review queue itself stays
  readable through the dedicated endpoint.

## Phase E — Results, progression and responsive UI (done)

- Compact completion screen kept (XP / accuracy / streak / level / new words),
  plus a wrapping `_DetailChips` row: checkpoint threshold, `Replay`,
  `Mistakes corrected`, `Mastered`, and `Credited N XP` when credited ≠ earned.
- Failed checkpoints never show enemy defeat/success; hero defeat plays on failure,
  enemy defeat on success (pre-existing Stage 2/3 behaviour, no Stage 4 content).
- XP-row overflow fixed (Expanded/Flexible + ellipsis) — no overflow at 320/360/393/430
  or at large text scales.
- `GlossaButton` debounce converted to a cancellable `Timer` disposed in `dispose()`
  (no pending-timer-after-dispose).

## Phase F — Final validation

- `flutter analyze` → **No issues found!** (7.8 s).
- `flutter test` → **414/414 passed** (Stage 3 baseline was 362), exit 0.
- `py -m pytest tests -q` (backend, SQLite) → **102 passed, 14 skipped**.
- `py -m pytest tests/test_stage6_postgres_concurrency.py -q` (isolated Postgres) →
  **11 passed + 3 subtests**.
- Focused combat suite `test/lesson_battle_animation_test.dart` → **23/23**.

## Files changed in Stage 3.5

Conflict resolutions: `lib/features/lessons/screens/lesson_runner_screen.dart`,
`lib/features/lessons/widgets/lesson_battle.dart`,
`lib/features/lessons/widgets/lesson_enemy.dart`.

Integration edits: `lib/features/lessons/widgets/battle_combat.dart`,
`lib/features/lessons/widgets/{translate,word_order,dialogue_complete}_widget.dart`,
`lib/core/widgets/glossa_button.dart`,
`lib/features/progression/screens/{level_up,hero_upgrade}_screen.dart`.

Backend test adaptations: `backend/tests/test_curriculum_blueprint.py`,
`backend/tests/test_stage3_1.py`, `backend/tests/test_stage6_progression.py`,
`backend/tests/test_stage6_postgres_concurrency.py`.

Flutter test updates: `test/lesson_battle_animation_test.dart`,
`test/stage6_integration_test.dart`, `test/stage824_responsive_layout_test.dart`,
`test/stage826_curriculum_coverage_test.dart`, `test/stage8_content_widgets_test.dart`.

Never staged: `Glossa_Animation_Review/`, `Glossa_Characters.zip`, `art_prototypes/`,
`tools/`. No commits, pushes, branch switches, resets or `git clean`.

## Blockers

None.
