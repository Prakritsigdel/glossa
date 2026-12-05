# Stage 6 — Complete Curriculum and Progression Validation

Working branch: `feature/curriculum-progression-validation`
Approved stable baseline: `3de7710`
Previous completed stage: Stage 5
Status: all phases complete; awaiting physical-device acceptance and
linguistic review.

## Baseline checks

- Verified current branch: `feature/curriculum-progression-validation`.
- Verified HEAD: `3de771070e75a395c8dd1fba0180cf02c19ffc79`.
- Working tree at start: clean apart from preserved untracked artwork, ZIP,
  tools and temporary animation harnesses.
- Read `STAGE_4_PROGRESS.md` and `STAGE_5_PROGRESS.md`.
- Stage 4 and Stage 5 physical-device approvals are recorded by the owner.

## Phase A — Curriculum integrity audit

Status: complete.

Inspected:

- `newari_lessons_content.json` through `app.curriculum_blueprint.load_curriculum()`.
- `glossa_dialogue_exercises.json` replacement logic.
- `backend/app/curriculum_blueprint.py::validate_curriculum`.
- `backend/seed.py`, Alembic migrations and the disposable PostgreSQL database.
- `backend/app/vocabulary_importer.py` and `newari_vocabulary.xlsx`.

Verified source counts (verified):

- 5 active units, 25 lessons, 175 exercises, 70 curriculum words.
- 322 curriculum XP (sum of lesson `xp_max` and exercise XP).
- 5 checkpoint lessons.
- Exercise distribution: matchWords 50, fillBlank 50, translate 25,
  dialogueComplete 50.
- Unit, lesson, exercise and word identifiers are unique.
- Unit lesson lists match the lesson set exactly.
- Lessons are ordered L01-L25 across units U1-U5.
- `validate_curriculum()` passes all structural/payload checks.
- No Unicode replacement characters; all 70 words contain Devanagari script.
- Curriculum word entries intentionally have no romanization field; romanization
  is supplied by exercise option payloads and the separate vocabulary workbook.

Verified seeded isolated database `glossa_migration_verify_stage6`:

- 5 `newari_v2` units, 25 lessons, 175 exercises, 70 `vocabulary_entries`,
  5 checkpoints.
- One legacy `new_en` unit row is created by migration 0008 and is not part of
  the active curriculum; it is not counted in the approved 5 units.
- Repeated curriculum seeding created 0 new lessons/exercises.
- Repeated vocabulary import created 0 new entries (70 already existed).
- One workbook warning is a skipped empty/summary row, not a content defect.

Linguistic accuracy was not reviewed by a native Newari speaker and is not
claimed. Suspect translations are out of scope for automated validation.

## Phase B — Complete learner journey validation

Status: complete.

Created disposable PostgreSQL database `glossa_migration_verify_stage6`,
migrated it to Alembic head, seeded curriculum and vocabulary, then started an
isolated API on port 18006 against that database only.

Updated the existing journey test fixture because it was stale after the
curriculum migrated to translate/dialogueComplete exercise payloads:

- Added translate and dialogueComplete answer payloads.
- Added matching type/review payload helpers.
- Updated type expectations to the active curriculum exercise types.
- Updated authoritative `correct_answers` and earned-XP expectations to include
  review-corrected mistakes and exclude in-place matching misses.

Result: `tests/test_full_curriculum_journey.py` — **3 passed, 1 skipped**.

Verified through the real API:

- Registration/authentication, initial locked state, direct locked access 403.
- All 25 lessons and 175 exercises completed by a new isolated test account.
- All five checkpoints completed.
- Final town map: all 25 lessons completed; course progress `is_complete: true`.
- Final account: XP 322, level 3, class Speaker, 25 lessons completed,
  70 words found, final hero stats (hp 200, attack 25, defense 22, speed 21,
  magic 23).
- Account isolation: a second account remained at zero XP/progress.
- Duplicate final attempt returned the stored result and did not create a
  second attempt row.

This is backend integration testing, not a Flutter/physical-device E2E journey.

## Phase C — XP, levels and hero progression

Status: complete.

Verified authoritative rules in `backend/app/progression.py` and curriculum
rules:

- Full XP for correct first answers.
- Half XP rounded up for corrected review answers.
- No XP for uncorrected misses; matching mistakes corrected in-place earn no
  review XP.
- Replay multiplier 0.25.
- Level curve `100 + 25*(level-1)`.
- Level 1-2 Traveler, 3-4 Speaker, 5-6 Guardian, 7+ Master.
- Hero stats equal base plus first-completion gains; replays add nothing.
- Final 322 XP resolves to level 3, 97 XP into level, 150 to next.

`tests/test_stage6_progression.py` and `tests/test_concurrent_xp.py`:
**11 passed**.

## Phase D — Checkpoint, failure and mistake correction validation

Status: complete.

Verified checkpoint threshold 0.8 on all five checkpoints. Added a focused
journey test that fails each checkpoint with two matching misses, checks the
next lesson remains locked, then passes it. Result: included in the 3 passing
journey tests.

Verified mistake correction from the journey fixture:

- Incorrect non-matching answers enter the review queue.
- Matching mistakes are corrected in-place and do not enter review.
- Wrong review attempts do not earn XP; corrected reviews earn half XP rounded
  up and do not duplicate original rewards.
- Incomplete review blocks completion.
- Duplicate finish/review submissions return the stored response.

## Phase E — Database persistence, isolation and reward integrity

Status: complete.

Verified on disposable `glossa_migration_verify_stage6`:

- Fresh Alembic migrations to head succeeded.
- Curriculum seeding succeeded; repeated seeding created 0 rows.
- Vocabulary import succeeded (70 entries); repeated import created 0 rows.
- Seeded counts: 5 active `newari_v2` units, 25 lessons, 175 exercises,
  70 vocabulary entries, 5 checkpoints.
- One legacy `new_en` unit row is created by migration 0008 and is outside the
  active curriculum.
- Journey progression persisted through API requests and session reuse.
- Separate account isolation verified in the journey suite.

- PostgreSQL concurrency suite: **11 passed + 3 subtests passed** against
  `glossa_migration_verify_stage6`; development database untouched.
- Full backend regression will be recorded in Phase G.

## Phase F — Frontend and animation integration validation

Status: complete.

Inspected and verified through existing deterministic tests:

- All 4 active exercise types render and interact across the full curriculum
  widget suite.
- Lesson HUD, enemy names, HP, XP, progress, review controls, results, town
  unlock states and profile presentation are covered by existing tests.
- Combat registry: 8 heroes, 15 enemies, 46 character clips, 11 effect clips,
  19 choreography archetypes, 365 frames; asset bounds, baselines, decodes and
  one-shot impact behavior verified.
- Victory registry: 8 mapped assets; female Speaker static fallback verified.
- Stage 4 victory sequence, duplicate navigation, failed-checkpoint distinction,
  reduced motion and disposal verified.
- Stage 5 provider-scope and hero-upgrade navigation guard verified.

Focused command:

`flutter test --no-pub test/combat_asset_validation_test.dart
test/lesson_battle_animation_test.dart test/stage4_victory_celebrations_test.dart
test/stage5_visual_performance_test.dart`

Result: **110/110 passed**.

No frontend defect was demonstrated in this phase; no production Flutter code
was changed. This is widget-level verification, not physical-device testing.

## Phase G — Final regression verification

Status: complete.

Commands and results:

- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: 435/435 passed.
- Focused Flutter animation/combat/victory/performance suites: 110/110 passed.
- `py -m pytest tests/test_full_curriculum_journey.py -q` against isolated API
  on port 18006 and `glossa_migration_verify_stage6`: 3 passed, 1 skipped.
- `py -m pytest tests/test_stage6_progression.py tests/test_concurrent_xp.py -q`:
  11 passed.
- `py -m pytest tests/test_stage6_postgres_concurrency.py -q` against
  `glossa_migration_verify_stage6`: 11 passed + 3 subtests passed.
- `py -m pytest tests -q` with `GLOSSA_TEST_POSTGRES_URL` set to
  `glossa_migration_verify_stage6`: 113 passed, 4 skipped, 3 subtests passed.
- `git diff --check`: clean; new tracker file also checked with
  `git diff --no-index --check`.

Actual defect corrected: the full-curriculum journey test fixture was stale
after the curriculum migrated to translate/dialogueComplete payloads. No
production Flutter or backend behavior was changed.

## Files changed

- `backend/tests/test_full_curriculum_journey.py` (modified)
- `STAGE_6_PROGRESS.md` (new)

No curriculum content, XP formula, replay policy, checkpoint threshold, hero
evolution rule, animation asset or production application code was changed.
The development database was not modified; all PostgreSQL testing used
`glossa_migration_verify_stage6`.

## Known limitations

- Native-speaker linguistic accuracy review remains outstanding. The app itself
  reports the curriculum as provisional and unverified.
- No Stage 6 physical-device testing has been performed or approved.
- A full Flutter/physical-device end-to-end course playthrough was not performed;
  backend integration and Flutter widget verification were separate.

## Findings

Findings will be recorded with evidence and classified as verified, inferred or
requiring external review. No speculative changes will be made.

## Test results

Results will be recorded after each phase.

## Remaining limitations

None identified yet.

## Final physical-device acceptance

Owner physical-device acceptance: APPROVED

The owner completed physical Android testing and approved Stage 6. All seven final smoke-test acceptance checks were marked complete. Native Newari linguistic review remains outstanding. A complete physical-device 25-lesson playthrough is not claimed.
