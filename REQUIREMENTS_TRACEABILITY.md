# Requirements Traceability (Final QA Pass)

| Requirement | Implementation (source) | Verification | Status | Evidence / limitation |
|---|---|---|---|---|
| New battle starts with 3 lives + full enemy HP | `backend/app/main.py` `_initialize_battle`, `start_lesson`; `backend/app/models.py` `LessonRun` | Code inspection; automated tests; developer physical verification (S25 Ultra, 2026-12-07) | Implemented | Developer physical PASS; independent participant UAT pending |
| Hero lives/enemy HP backend-authoritative | `backend/app/main.py` answer/start/attempts; `lib/shared/providers/game_state_provider.dart` | Code inspection; Flutter automated tests; developer physical verification (2026-12-07) | Implemented | Developer physical PASS; independent participant UAT pending |
| Wrong answer/matching pair/review loses 1 life | `backend/app/main.py` battle event handling | Code inspection; unit/progression tests | Implemented | Add dedicated PG cases pending |
| Correct answers never restore lives | `_apply_battle_mutation` | Code inspection | Implemented | Pending dedicated test |
| Deterministic proportional enemy damage; pair share once | `_damage_structure_for_exercises`, match/review handlers | Code inspection | Implemented | Pending dedicated test |
| Duplicate submission no double mutation | `LessonRunBattleEvent` unique key + request history | Code inspection; existing idempotency tests pass | Implemented | Pending concurrency PG run |
| Defeat persists / blocks answers+completion+rewards | `start_lesson`/`answer`/`abandon`/`submit_lesson_attempt`; frontend guards | Code inspection | Implemented | Manual restart test pending |
| Retry creates fresh authorized run | runner defeat -> result -> Retry; `startLesson` | Code inspection | Implemented | Manual test pending |
| Defeat result experience | `lib/features/progression/screens/level_up_screen.dart`, runner navigation | Code inspection; analyze passes | Implemented | Manual visual confirmation pending |
| Signup no non-functional Google control | `lib/features/authentication/screens/signup_screen.dart` | `test/final_academic_polish_test.dart` PASS | Passed | Automated |
| Login password reset unavailable message | `lib/features/authentication/screens/login_screen.dart` | `test/final_academic_polish_test.dart` PASS | Passed | Automated |
| Email normalization | `backend/app/schemas.py` | `test_auth_security.py` PASS | Passed | Automated |
| Existing XP/replay/review/mastery rules preserved | existing progression code/tests | 48 progression tests passed (prior), 447 Flutter tests pass | Passed (regression) | Full backend suite not fully rerun after small fixes |

## Strict battle health closure (2026-12-07)
- Battle health (init 3 hearts/full HP, wrong -1 life, correct damage, match-pair correct/wrong, duplicate no-op, invalid no life loss, 3rd mistake terminal defeat, defeated rejects answer/completion, no XP/progress on defeat, retry fresh run, historical defeated run retained, completion exhausts HP, concurrent wrong answers cannot bypass defeat, review wrong deducts life, correct review damages without restoring life, legacy run compatible, defeated state persists across API restart): covered by `backend/tests/test_battle_health_integration.py` (15 passed with compat) and `backend/app/main.py` defeat guard.
- Migration 0013: fresh/0012-upgrade verified earlier on disposable DBs; incompatibility rejection covered by `test_migration_0013_compatibility.py`.
- Full regression: 145 passed, 0 failed, 4 skipped, 1 warning, 17 subtests (disposable PG, clean DB).
- Journey: 4/4 journey scenarios covered across clean isolated envs including actual restart persistence test PASS.
