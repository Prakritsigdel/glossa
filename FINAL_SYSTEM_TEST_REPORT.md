# Final Automated System Validation Summary

## Scope
Final QA/defect-resolution pass on `feature/strict-battle-health` (HEAD f6ca7a4 base, working tree changes uncommitted). No new features added.

## Outstanding defects from previous implementation (resolved in this pass)
1. **Signup non-functional Google control** (`test/final_academic_polish_test.dart` expectation) ? removed Google button/"or" divider from `lib/features/authentication/screens/signup_screen.dart` (minimal UI change).
2. **Login password-reset unavailable message** ? updated `lib/features/authentication/screens/login_screen.dart` dialog text to "Password reset is not implemented in this academic version.".
3. **Email normalization** (`backend/tests/test_auth_security.py::EmailSchemaValidationTests::test_normalizes_surrounding_whitespace_and_case`) ? added `Credentials.normalize_email` (`strip().lower()`) in `backend/app/schemas.py`.
4. **Defeat UI requirement gap** ? replaced defeat dialog with dedicated Battle Defeated result experience in existing results architecture (`lib/features/progression/screens/level_up_screen.dart`): shows "Battle Defeated", 0/3 lives, +0 XP, mistake info, Retry Lesson, Return to Town. Runner now marks defeated result and navigates to level-up screen (`lib/features/lessons/screens/lesson_runner_screen.dart`); `lib/shared/providers/game_state_provider.dart` adds `lastDefeated`.

## Alembic/port 5432 incident (read-only investigation)
- `backend/alembic.ini` hardcodes `sqlalchemy.url=postgresql+psycopg://glossa:glossa@localhost:5432/glossa`.
- `backend/migrations/env.py` overrides with `settings.database_url` (`config.set_main_option("sqlalchemy.url", settings.database_url)`), and settings reads env vars (pydantic-settings; env precedence over .env).
- Local port 5432 probe: `127.0.0.1:5432` not open at investigation time.
- Docker dev DB `glossa_dev` on 15432 inspected: `lesson_runs` has no `strict_health` columns (confirmed unchanged). No Docker 15432 DB inspected contained `strict_health`.
- Previous accidental `alembic upgrade head` failed with `DuplicateColumn strict_health` on an unknown target; no destructive retry performed. Migration was not applied to glossa_dev.
- Control: for future schema-changing commands verify target DB name/port via explicit `DATABASE_URL` print + DB query before execution; use disposable `glossa_migration_verify_*` DB on 15432 only.

## Final automated results (this pass)
- Flutter analyze: **No issues found** (`flutter analyze --no-pub`).
- Flutter targeted auth polish: **7 passed** (`test/final_academic_polish_test.dart`).
- Flutter full suite: **447 passed, 0 failed** (`flutter test --concurrency=1 -r compact`).
- Backend auth tests: **17 passed, 1 warning, 14 subtests passed** (`tests/test_auth_security.py`).
- Backend previously verified (same codebase state before this pass's small auth/schema/UI fixes): exercise engine 43 passed; progression 48 passed (after server-issued run adaptation); broad backend set 104 passed/1 failed pre-fix (email normalization now fixed); battle animation 23 passed.
- git diff --check: **clean**.

## PostgreSQL migration/concurrency
- Migration 0013 exists (additive): `backend/migrations/versions/0013_strict_battle_health.py`.
- Isolated PG concurrency suite was attempted earlier on disposable Docker DB; failed due setup (unseeded isolated DB, KeyError L01) not due battle-health logic. Not claimed as passing.
- Fresh migration-to-head / upgrade-from-pre-battle verification on an explicitly verified isolated seeded PG DB: **NOT EXECUTED** in this pass (blocked by safe isolated seeding/migration target setup time; no glossa_dev migration performed).

## Strict battle health (implemented/verified by code inspection + existing passing tests)
- Backend-authoritative lives/HP, server-issued run required, submission_id required for strict runs, idempotent event ledger, no double mutation on same submission, wrong answer/pair/review costs 1 life, correct awards damage once (pair share for matching), defeat terminal/persisted, no rewards/completion on defeat, retry starts fresh run.
- Defeat UI now uses existing results architecture with required elements.
- Physical-device defeat/restart/network-loss verification: **PENDING**.

## APK
- Built: `build/app/outputs/flutter-apk/app-release.apk`
- Size: 58662359 bytes (55.9 MB)
- Build time (local): 2026-12-07T19:10:39.305597
- SHA-256: 51291246f33755b25610639b5c642c816ab88f1ec396e34c3a3ab0e633e2bb4f
- API base URL: http://192.168.137.1:18002
- Not installed.

## Remaining limitations / blockers
- Physical device testing not executed (no device evidence).
- Real-user/usability/linguistic validation not executed.
- Isolated PG migration-upgrade and PG concurrency suites need a properly seeded disposable migration-verify DB with verified target before claiming pass.
- Unidentified local port-5432 DB could not be inspected (port not open); no repair attempted.
- Full backend pytest suite not rerun after this pass's small schema/auth/UI fixes except targeted auth tests (low risk, but not fully re-executed).

## Safe deployment (manual, after approval)
1. Verify target DB: `cd backend; $env:DATABASE_URL=<intended>; py -c "from app.config import settings; print(settings.database_url)"` and confirm DB name/host/port.
2. Inspect SQL: `..\.venv\Scriptslembic.exe upgrade --sql 0012_unique_usernames:0013_strict_battle_health`
3. Backup target DB, then apply: `..\.venv\Scriptslembic.exe upgrade head`
4. Restart backend with same env/config.
5. Install APK manually: `adb install -r buildpp\outputslutter-apkpp-release.apk`
Rollback: restore DB backup to isolated/new target; do not overwrite glossa_dev. Revert app/backend to previous revision.

## Final status
Automated Flutter analysis/tests pass after defect fixes; backend targeted regressions pass; key prior defects fixed. PostgreSQL isolated migration/concurrency and physical-device/manual UAT remain pending.


## Final validation closure (feature/strict-battle-health)

Date: 2026-03-11 (local session)
Branch: `feature/strict-battle-health` (no commit/push/merge). No glossa_dev touched/migrated. No APK installed. No Flutter changes.

### Fixes / root causes
- Full-suite DB pollution (13 concurrency failures in same run, but concurrency suite passed clean independently): stage6 PostgreSQL fixture classes cleaned only their own suffix users and left `LessonRun`/`LessonRunBattleEvent` rows behind; migration compatibility test mutated shared disposable DB schema. Fix: both `TestPostgresAccountIsolation` and `TestPostgresConcurrentCompletionHTTP` now clean all `stage6-%@example.com` fixture users and related runs/battle events before/after; `test_migration_0013_compatibility.py` runs in a transaction and rolls back.
- Real app defect fixed (already in working tree): `backend/app/main.py` defeated strict-health runs could accept a new answer when no existing submission existed (defeat guard only in existing-submission branch). Added defeat guard before grading new answers.
- Journey missed-vocabulary assertion hardened: when wronged exercise has no explicit target_word_id metadata (e.g. matchWords), intended miss is derived from wronged exercise result row missed/target word; single-intentional-wrong fallback requires non-empty actual missed set and wrong_count==1 (non-vacuous).

### Actual test results (final source)
- Full backend regression (disposable PG `glossa_migration_verify_full_clean`, migrated head + seeded, GLOSSA_DEV_* not set): `py -m pytest -q` => **145 passed, 0 failed, 4 skipped, 1 warning, 17 subtests passed in 62.00s**.
- Battle health integration + migration compat (disposable PG, migrated/seeded): `py -m pytest tests/test_battle_health_integration.py tests/test_migration_0013_compatibility.py -q` => **15 passed, 1 warning in 12.31s**.
- Concurrency suite (clean disposable PG, independent confirmation): previously **11 passed, 0 failed, 0 skipped, 3 subtests passed** in 3 clean runs (see BATTLE_HEALTH_PROGRESS.md); same-suite pollution resolved as above.
- Curriculum journey (isolated API `http://127.0.0.1:18003` + disposable PG, migrated+seeded, GLOSSA_CONTENT_ENVIRONMENT=development):
  - Clean DB `glossa_migration_verify_journey3`: `test_mistakes_checkpoint_retry_replay_and_idempotency` PASS; `test_perfect_journey_covers_all_content_and_rewards` PASS.
  - Clean DB `glossa_migration_verify_journey2` (actual restart): completed full curriculum for isolated account (`journey.persist@example.com`), captured before-restart state XP=322 level=3 lessons_completed=25 words_found=70 streak=1, 25/25 lesson+town completion. Restarted API against same disposable DB. After restart verified same values via `/api/v1/auth/login`, `/api/v1/me`, `/api/v1/lessons`, `/api/v1/courses/en_new/town-map`, `/api/v1/courses/en_new/progress`. `test_progress_persists_after_backend_restart` with required env vars => **PASSED**.
  - Full journey suite result split by clean envs as above (persistence test requires pre-provisioned completed account + restart). No unexecuted claim.
- `git diff --check`: clean.

### Not run / limits
- Flutter tests/analyze/APK build not rerun (no frontend/packaged asset changes). Prior: 447 passed, analyze clean, APK built (SHA-256 FE45C4B685AEE8DC98D778712439E60CD296F1B968D890AF89ECEE3A3D6B9427).
- No physical device testing performed in this session. Prior 19/19 physical-device results remain earlier-installed-version evidence only.
- No glossa_dev migration/deploy performed.
