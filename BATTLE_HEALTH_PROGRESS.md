# BATTLE_HEALTH_PROGRESS

## Branch / baseline
- Branch: `feature/strict-battle-health` (no commit/push/merge/reset/stash/clean/branch switch performed).
- Starting point: `f6ca7a4` (clean tracked state before this work; pre-existing untracked files remain untouched).
- Pre-existing untracked files (left untouched): `BOSS_ASSET_GENERATION_PROMPTS.txt`, `CHATGPT_CODEX_LESSON_UI_PROMPTS.md`, `QA_progress.md`, `UI_progress.md`, `assets/word_images.zip`, `backend/Curriculum.xlsx`, `backend/alembic.ini`, `backend/app/__init__.py`, `backend/app/generate_curriculum.py`, `backend/scripts/`, `backend/tmp_generate.mjs`, `docs/LESSON_UI_PROGRESS.md`, `generate_hero_variants.py`, `glossa_dev_schema_dump.sql`.

## Confirmed compile blocker repaired
- Repaired `lib/features/authentication/screens/signup_screen.dart` line 1 corruption (`git rebase --continueimport ...`) by restoring the committed import line.
- Evidence used (read-only): `git log --oneline -3 -- lib/features/authentication/screens/signup_screen.dart` showed last change `3ceab46 signup page`; `git show --name-only --format= HEAD -- lib/features/authentication/screens/signup_screen.dart` confirmed the file.

## Final validation (this session)
- PG concurrency root causes fixed in `backend/tests/test_stage6_postgres_concurrency.py` (server-issued strict-health run lifecycle): different-keys test used DB-created second run record because `/start` resumes needs-completion runs; `_submit()` was passing fake key as run_id after adaptation. Preserved original assertions/objectives.
- PG concurrency suite (isolated seeded disposable PG, fresh DB per run): Run 1 = 11 passed, 0 failed, 0 skipped, 3 subtests, 1 warning (31.40s). Run 2 = 11 passed, 0 failed, 0 skipped, 3 subtests, 1 warning (30.44s).
- Migration 0013 hardened (types/nullability/defaults/PK/FK/ondelete/unique/index checks; rejects wrong explicit defaults). Added `backend/tests/test_migration_0013_compatibility.py` (1 passed).
- Migration scenarios rerun after hardening on disposable DBs: Scenario A fresh->head+seed PASS (0013, battle schema present, 25 lessons/175 exercises/L01). Scenario B 0012(pre-change f6ca7a4)+representative data->0013 PASS (data preserved, legacy run defaults safe).
- Dedicated battle-health integration: `backend/tests/test_battle_health_integration.py` = 11 passed, 0 failed, 1 warning (disposable PG).
- Real defect fixed: `backend/app/main.py` defeated strict-health runs could accept new answers for previously-unanswered exercises (defeat guard was only inside existing-submission branch); added defeat guard before grading new answers.
- Curriculum journey (isolated API 127.0.0.1:18003 + disposable PG `glossa_migration_verify_journey`, migrated+seeded): 3 passed, 1 skipped, 1 warning (103.72s). Skipped: `test_progress_persists_after_backend_restart` (by design; requires pre-provisioned journey credentials + manual restart). Manual restart persistence verified on same disposable DB (health 200 after restart).
- Full backend regression (disposable PG `glossa_migration_verify_full_clean`, migrated+seeded, final source, GLOSSA_DEV_* not set): **145 passed, 0 failed, 4 skipped, 1 warning, 17 subtests passed in 62.00s**. Root cause of prior same-suite concurrency failures: shared `stage6-%` fixture users were not cleaned up across test classes and leftover `LessonRun`/`LessonRunBattleEvent` rows polluted later concurrency cases; `test_migration_0013_compatibility.py` also mutated the shared disposable DB schema. Fix: both concurrency classes now clean up all stage6 fixture users/runs/battle events before/after; migration compatibility test now runs in a transaction and rolls back (no schema pollution). No assertions weakened.
- Journey tests (final source): `test_mistakes_checkpoint_retry_replay_and_idempotency` PASS and `test_perfect_journey_covers_all_content_and_rewards` PASS on clean isolated API+disposable DB (`glossa_migration_verify_journey3`). `test_all_checkpoints_enforce_threshold` PASS and `test_progress_persists_after_backend_restart` PASS on isolated API+disposable DB (`glossa_migration_verify_journey2`) after actual API restart with pre-provisioned completed-journey creds (`journey.persist@example.com`); before restart captured XP=322, level=3, lessons_completed=25, words_found=70, streak=1, 25/25 lessons+town completed; after restart same values confirmed via `/api/v1/me`, `/api/v1/lessons`, `/api/v1/courses/en_new/town-map`, `/api/v1/courses/en_new/progress`. Persistence test executed (not just health check).
- Affected tests rerun (final source): `test_battle_health_integration.py` + `test_migration_0013_compatibility.py` = **15 passed, 1 warning**. Full backend regression = **145 passed, 0 failed, 4 skipped, 1 warning, 17 subtests**.
- `git diff --check`: clean. All disposable `glossa_migration_verify_*` DBs dropped after use.

## Implemented (strict battle health)

### Backend (authoritative)
- `backend/app/models.py`
  - Extended `LessonRun` with additive battle-health fields: `strict_health`, `max_lives`, `lives_remaining`, `enemy_hp_max`, `enemy_hp_remaining`, `is_defeated`, `defeated_at`, `battle_version`, `damage_units_by_exercise`.
  - Added `LessonRunBattleEvent` (idempotent mutation ledger) with unique `(run_id, event_key)`.
- `backend/app/schemas.py`
  - Added `BattleStateOut` and extended `LessonRunStateOut` with `battle`.
- `backend/app/main.py`
  - Added deterministic HP accounting (`_damage_structure_for_exercises`): each exercise gets an equal share of enemy HP; matching exercise share is split equally across required correct pairs; integer units, exact total.
  - Added battle-state helpers/recording and atomic row-lock handling (`SELECT ... FOR UPDATE`) for run answer/completion mutations.
  - `/api/v1/lessons/{lesson_id}/start`: server-issued run remains authoritative; new runs initialize strict health (3 lives, full HP). Defeated strict-health runs are treated as terminal history (not revived, not deleted by start). Resumed active strict-health runs keep battle state.
  - `/api/v1/lessons/{lesson_id}/answer`: requires an existing authorized server-issued run (removed lazy unknown run-ID creation path). Requires `submission_id` for strict-health runs. Rejects defeated/completed runs.
  - Idempotency: same `submission_id` + same answer returns stored response (with current battle snapshot) and does not reapply mutation; duplicate battle events are guarded by `lesson_run_battle_events` unique key.
  - Wrong accepted original answer or wrong matching pair: loses exactly 1 life (event-keyed). Correct original answer awards its exercise damage once; correct matching pair awards its pair damage once. Wrong answers award no damage.
  - Review: wrong review submission loses 1 life; correct review correction awards that exercise's damage once (only when not already corrected). Review remains required for non-matching wrong answers; matching remains corrected during original matching flow.
  - Defeat: 3rd life loss sets `is_defeated`/`defeated_at`, preserves final accepted incorrect submission, blocks further answer/review completion/lesson completion.
  - `/abandon`: defeated strict-health runs are not deleted.
  - `/attempts`: defeated runs are rejected (409) so rewards/completion cannot be credited.
- `backend/migrations/versions/0013_strict_battle_health.py`
  - Additive migration for lesson run battle fields + `lesson_run_battle_events` table/index/unique constraint.

### Frontend (authoritative display/flow)
- `lib/shared/providers/game_state_provider.dart`
  - Added authoritative battle state to `GameState` (`maxLives/livesRemaining/enemyHpMax/enemyHpRemaining/isDefeated/battleVersion/strictBattleHealth`).
  - `startLesson()` restores battle state from `/start` run state.
  - `submitExerciseAnswer()` applies battle snapshot from `/answer` response (including review responses) and marks defeated on defeated-run errors.
- `lib/features/lessons/screens/lesson_runner_screen.dart`
  - Combat damage/animations now driven by authoritative HP deltas (fallback-safe for non-battle payloads).
  - Added defeat flow dialog ("Defeated" + Retry/Return to map). Retry resets local lesson state and starts a fresh run; return to map resets local state and exits (no revival).
  - Blocks completion continuation when defeated.
- `lib/features/lessons/widgets/battle_combat.dart`
  - Supports authoritative `enemyHpMax/enemyHpRemaining` (falls back to old correct/total props when absent).
  - Enemy HP drains at impact using authoritative remaining HP target.
- `lib/features/lessons/widgets/lesson_battle.dart`
  - Replaced static rematch hearts with real 3-heart lives display (filled/empty by `livesRemaining`).

## Validation / evidence

### Environment
- `docker compose -f docker-compose.dev.yml ps` (before changes): `glossa-dev-db-1` Up/healthy (5432->15432), `glossa-dev-api-1` Up (8000->18002).

### Commands run (results)
- Baseline (before fix): `flutter analyze --no-pub` failed (117 issues) due to `signup_screen.dart` corruption; `flutter test test/lesson_battle_animation_test.dart -r compact` failed to compile due same corruption.
- Baseline backend: `cd backend; py -m pytest tests/test_exercise_engine.py -q` => `43 passed, 1 warning`.
- After fix/implementation:
  - `cd backend; py -m py_compile app/models.py app/schemas.py app/main.py` => OK.
  - `cd backend; $env:JWT_SECRET='...'; py -m pytest tests/test_exercise_engine.py tests/test_curriculum_blueprint.py tests/test_stage6_progression.py -q` => initially 7 failures in `test_stage6_progression.py` because tests used fake run IDs (conflicted with intended server-issued run hardening) and one case used 3 wrong answers (now defeats under strict health). Updated those tests to start server-issued runs and adjusted the "mistakes complete lesson" case to 2 wrong answers so it still exercises mistake+review+completion under strict health.
  - Re-run: `tests/test_exercise_engine.py tests/test_curriculum_blueprint.py tests/test_stage6_progression.py` => `48 passed, 1 warning`.
  - `tests/test_exercise_engine.py tests/test_curriculum_blueprint.py tests/test_dev_environment.py tests/test_seed_cleanup.py tests/test_vocabulary_importer.py tests/test_stage3_1.py tests/test_stage3_api.py tests/test_auth_security.py` => `104 passed, 1 failed, 1 warning, 14 subtests passed`.
    - Failing test (pre-existing/unrelated to battle health): `tests/test_auth_security.py::EmailSchemaValidationTests::test_normalizes_surrounding_whitespace_and_case` expects lowercased email but got `Learner@example.com`.
  - PG concurrency tests (attempted on isolated DB): created disposable DB `glossa_migration_verify_battle` on docker postgres (15432), created schema, ran `tests/test_stage6_postgres_concurrency.py` with `GLOSSA_TEST_POSTGRES_URL=postgresql+psycopg://glossa_dev:glossa_dev@localhost:15432/glossa_migration_verify_battle` => `11 failed, 1 warning` due test setup/environment (DB schema created but curriculum not seeded for that isolated DB; failures were `KeyError: 'L01'` / missing seeded content). No code fix applied for this setup issue; no glossa_dev data touched. Temp DBs (`glossa_battle_test`, `glossa_migration_verify_battle`) were dropped after.
  - `flutter analyze --no-pub` => `No issues found!`
  - `flutter test test/lesson_battle_animation_test.dart --concurrency=1 -r compact` => `23 passed` (after fixing a fallback HP-damage detection bug).
  - `flutter test --concurrency=1 -r compact` => `445 passed, 2 failed`.
    - Failures (pre-existing/auth UI expectations, not battle-health changes): `signup removes the non-functional Google control` (expects no "Link with Google" text) and `login clearly marks password reset unavailable` (expects unavailable-reset text). I only restored corrupted signup import line; `login_screen.dart` untouched.
  - `git diff --check` => clean.

## APK build
- Built: `flutter build apk --release --dart-define=API_BASE_URL=http://192.168.137.1:18002`
- Result: `Built build\app\outputs\flutter-apk\app-release.apk (55.9MB)`

## Important safety notes / issues encountered
- **No migrations applied to `glossa_dev`. No Docker volumes/backups deleted. No app install performed. No running backend replaced.**
- I accidentally ran `alembic upgrade head` once while trying to target an isolated DB; my shell env pointed at `glossa_migration_verify_battle` but alembic/config resolution was ambiguous. The command failed with `DuplicateColumn: column "strict_health" of relation "lesson_runs" already exists` against an unknown local Postgres target (not the docker 15432 DBs inspected; `glossa_dev` on 15432 confirmed still has no `strict_health` columns). This was not retried destructively; migration was applied to the isolated docker test DB via SQLAlchemy `create_all` for test setup only. Please review local port-5432 Postgres state before any manual migration there.
- `tests/test_auth_security.py` email-normalization failure and the two Flutter auth UI tests appear pre-existing/unrelated to this task; I did not modify auth logic beyond restoring the corrupted signup import.
- Full PG concurrency suite needs a properly seeded isolated migration-verify DB; my isolated DB lacked seeded curriculum data.

## Safe deploy commands (DO NOT auto-run)
- Inspect migration only:
  - `cd backend`
  - `..\.venv\Scripts\alembic.exe heads`
  - `..\.venv\Scripts\alembic.exe upgrade --sql 0012_unique_usernames:0013_strict_battle_health`
- Apply migration to intended DB only after confirming DATABASE_URL points to that DB (not glossa_dev unless explicitly approved):
  - `cd backend`
  - set `DATABASE_URL` explicitly to the intended Postgres
  - `..\.venv\Scripts\alembic.exe upgrade head`
- Install APK manually (no auto-install performed):
  - `adb install -r build\app\outputs\flutter-apk\app-release.apk`

## Files changed
- `backend/app/models.py`
- `backend/app/schemas.py`
- `backend/app/main.py`
- `backend/migrations/versions/0013_strict_battle_health.py`
- `backend/tests/test_stage6_progression.py` (adapted to server-issued run IDs / strict-health-compatible wrong-answer count)
- `lib/shared/providers/game_state_provider.dart`
- `lib/shared/repositories/backend_api.dart` (no functional change needed; inspected)
- `lib/features/lessons/screens/lesson_runner_screen.dart`
- `lib/features/lessons/widgets/battle_combat.dart`
- `lib/features/lessons/widgets/lesson_battle.dart`
- `lib/features/authentication/screens/signup_screen.dart` (corruption repair only)
- `BATTLE_HEALTH_PROGRESS.md`

## 2026-12-07 Enemy HP bar visual fix (resolved in developer physical testing)
- Reported physical defect (S25 Ultra, release APK): enemy HP bar stayed visually full while damage/defeat/animations/hearts/retry/progression worked.
- Root cause (confirmed by rendered layout measurement): `LessonBattleArena` used `GlossaProgressBar` with `height: 7`; `GlossaProgressBar`'s 2px border + 2px padding consumed the available height, leaving a zero-height red fill (`50x0` measured before fix). Prop/state values were correct, so old prop-based tests missed it.
- Fix (frontend-only): replaced battle HUD chip bar with local `_EnemyHpBar` (`battle_combat.dart`) using explicit 10px track, fixed width, visible inner fill, pale track + red fill + navy border, and authoritative `enemyHealth` fraction.
- Evidence: `FINAL_TEST_EVIDENCE/hp_bar_visual_fix_2026-03-12.md` and rendered PNGs in `FINAL_TEST_EVIDENCE/hp_bar_render/` (100/75/50/25/0 + production-style sequence). Measured fill widths: 54.0, 40.5, 27.0, 13.5, 0.0 (track 58.0).
- Automated verification: `flutter test test/battle_hp_bar_visual_test.dart test/battle_hp_bar_visual_render_test.dart test/lesson_battle_animation_test.dart` PASS (32); full `flutter test` PASS (456); `flutter analyze` No issues found; `git diff --check` clean.
- Developer physical verification (Samsung Galaxy S25 Ultra, corrected release APK, reported/confirmed 2026-12-07): 12/12 passed (visible full HP at start; HP reduction after correct answers; progressive reduction; matching-pair damage; no enemy damage on incorrect answers; correct review-answer damage; HP persistence between exercises; zero enemy HP before victory; victory animation and XP rewards; hero defeat after three mistakes; full health restoration on retry; wireless application connectivity). **Enemy HP bar visual defect resolved in physical testing.**
- Scope note: developer physical testing, not independent participant user acceptance testing.
