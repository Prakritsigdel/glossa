# Glossa — Final Academic Polish Progress

Working branch: `feature/university-submission-polish`
Approved stable baseline: `1574d158349efe9bfbabbc59b85675b4c77fc66e`
Status: implementation and automated verification complete; awaiting owner
physical-device testing and approval.

## 1. Initial branch and baseline

- Branch verified: `feature/university-submission-polish`.
- HEAD verified: `1574d158349efe9bfbabbc59b85675b4c77fc66e`.
- Tracked working tree at start: clean.
- Pre-existing untracked files preserved:
  - `Glossa_Animation_Review/`
  - `Glossa_Characters.zip`
  - `art_prototypes/`
  - `test/tmp_victory_measure_test.dart`
  - `test/tmp_victory_render_test.dart`
  - `tools/`
- Stage 4, Stage 5 and Stage 6 trackers reviewed.
- Prior university audit conclusion: "Ready for academic submission after minor corrections."

## 2. Audit findings and status

### Completed and verified

1. Misleading audio-native-speaker marketing text.
   - Replaced with accurate wording on Welcome and Auth Brand Header.
   - Screenshot tests check the new copy and absence of `real recordings`.

2. Non-functional Google login.
   - Removed visible Google button and separator from Signup.
   - Removed stale commented Google placeholder from Login.
   - Regression test asserts no `Link with Google` control and no orphaned `or`.

3. Unclear password recovery control.
   - Kept the control but changed dialog text to explicitly say password reset is
     not implemented in this academic version.

4. Misleading course availability.
   - Language selection now explicitly says English-to-Newari is currently
     available and other languages are planned.
   - Existing supported-course filter still prevents placeholder courses from
     being selectable.

5. `.com`-only email validation.
   - Removed backend `.com` restriction.
   - Added whitespace/case normalization before Pydantic `EmailStr`.
   - Added a shared Flutter email validator.
   - Tests cover `.com`, Yahoo, Outlook, `.edu.np`, `.ac.uk`, `.org`, `.net`,
     malformed local part/domain, whitespace and missing domain.

6. Predictable production JWT fallback.
   - Production settings reject missing, empty, default or weak secrets.
   - Production Compose requires `JWT_SECRET`.
   - Tests cover production rejection, valid secret, development behavior,
     invalid JWT signature and expired JWT.

7. Login brute-force exposure.
   - Added process-local rolling login limiter: 5 failures per 60 seconds per
     normalized email and per direct client IP.
   - Throttled response uses HTTP 429 with `Retry-After`.
   - No permanent lock and no arbitrary forwarded-header trust.
   - Tests cover throttling, recovery and window expiry.

8. Unrestricted production CORS default.
   - Changed default from `*` to localhost origins.
   - Local Android/ADB workflow is unchanged.
   - HTTPS remains a documented deployment requirement.

9. Production Docker startup curriculum risk.
   - Confirmed reproducible: production API lacked curriculum and dialogue JSON.
   - Added Compose mounts for curriculum and dialogue JSON.
   - Runtime-verified with isolated project and disposable database.

10. Curriculum seeding and idempotency.
    - Verified 5 units, 25 lessons, 175 exercises, 70 words, 322 XP and
      5 checkpoints.
    - Repeated seed created 0 lessons/exercises.

11. Hero evolution label mismatch.
    - Corrected character-selection text to distinguish backend class thresholds
      from visual look changes.
    - Backend thresholds and animations unchanged.

12. Misleading mastery statistics.
    - Label now says corrected review answers are included when applicable.
    - Calculations and API fields unchanged.

13. Welcome overflow at 320 px and 1.3x text scale.
    - Fixed decorative waveform rows to flex without a 1.8 px overflow.
    - Regression test covers 320 × 568, 360 × 640 and 430 × 932 at 1.0x and
      1.3x text scale.

### Intentionally postponed

1. Distributed rate limiting.
   - Current implementation is intentionally process-local and documented.
   - Redis or reverse-proxy shared limiting is production deployment work.

2. Native-speaker linguistic review.
   - Not a software change and cannot be fabricated.
   - README states the curriculum remains provisional and unverified.

3. Additional Nepal language courses.
   - Maithili, Tharu and Tamang are roadmap only, not implemented.

4. Full physical-device playthrough.
   - Requires owner device testing.

## 3. Exact modified and newly created files

Production and documentation:

- `README.md`
- `docker-compose.yml`
- `backend/.env.example`
- `lib/core/validation/email_validator.dart`
- `lib/features/authentication/screens/login_screen.dart`
- `lib/features/authentication/screens/signup_screen.dart`
- `lib/features/authentication/widgets/auth_brand_header.dart`
- `lib/features/character/screens/character_selection_screen.dart`
- `lib/features/onboarding/screens/language_selection_screen.dart`
- `lib/features/onboarding/screens/welcome_screen.dart`
- `lib/features/progression/screens/level_up_screen.dart`
- `backend/app/schemas.py`
- `backend/app/config.py`
- `backend/app/main.py`
- `backend/app/rate_limit.py`

Tests and trackers:

- `FINAL_ACADEMIC_POLISH_PROGRESS.md`
- `backend/tests/conftest.py`
- `backend/tests/test_auth_security.py`
- `test/final_academic_polish_test.dart`
- `test/welcome_screen_test.dart`
- `test/language_selection_test.dart`

No approved animation asset, curriculum JSON file, XP formula, replay multiplier,
checkpoint threshold, hero evolution rule or hero stat calculation was changed.

## 4. Before-and-after behavior

1. Welcome: previously implied native-speaker recordings; now accurately names
   English-to-Newari and interactive RPG learning.
2. Signup: previously showed a fake Google button; now no unimplemented auth.
3. Login: previously said contact support; now clearly states password reset is not
   implemented in this academic version.
4. Language selection: previously used general flavor text; now explicitly names
   the only available course and future-plan status.
5. Email: previously blocked `.edu.np`, `.ac.uk`, `.org` and `.net`; now accepts
   valid addresses and normalizes whitespace/case.
6. JWT: production Compose previously used predictable fallback; now startup
   requires a strong secret.
7. Login attacks: no throttling; now temporary 60-second rolling throttle.
8. CORS: production default was `*`; now localhost-origin default.
9. Docker: production startup lacked curriculum files; now mounts required JSON.
10. Character selection: said only gear changes at 3/5/10; now also names backend
    class thresholds at 3/5/7.
11. Mastery: said only "Mastered"; now says corrections are included when present.
12. Welcome small-screen: had a 1.8 px overflow at 320 px with 1.3x text; now
    responsive.

## 5. Email validation examples

Accepted:

- `learner@gmail.com`
- `learner@yahoo.com`
- `learner@outlook.com`
- `student@patancollege.edu.np`
- `student@beds.ac.uk`
- `admin@example.org`
- `admin@example.net`

Rejected:

- empty string
- `no-at-example.com`
- `@example.com`
- `missing-domain@`
- `spaces in@example.com`
- `user@example`

Whitespace surrounding a valid address is trimmed before validation and before
backend normalization. Duplicate registration remains protected and existing
accounts can still log in.

## 6. Authentication rate limiting policy and limitations

Policy:

- 5 failed attempts per 60-second rolling window.
- Keys: normalized email and direct client IP.
- Response: HTTP 429 with `Retry-After`.
- Recovery: automatic after the oldest failure exits the window.
- No permanent lock.
- No trusted forwarded IP headers.
- Bounded key count and thread-safe updates.

Limitation:

- In-memory limiter is process-local.
- A multi-process or multi-replica production deployment must use shared rate
  limiting infrastructure. This is documented and was not added.

## 7. JWT configuration verification

- Production rejects missing secret, empty secret, default development secret
  and secrets shorter than 32 characters.
- Production accepts a strong secret.
- Development retains the explicit local development secret and warning
  behavior.
- JWT algorithm and expiration behavior unchanged.
- Tests verify:
  - production default rejection
  - production short-secret rejection
  - production strong-secret acceptance
  - invalid signature rejection
  - expired token rejection

## 8. Docker startup and seeding verification

Verified in isolated project `glossa_final_polish_test`:

- Docker available.
- Production Compose rejected startup when `JWT_SECRET` was missing.
- With a generated secret, build and startup succeeded.
- `/health` returned `content_environment=production`.
- Alembic migrations ran to head.
- `seed.py` seeded the expected curriculum.
- API restart repeated seeding with 0 created lessons/exercises.
- SQL counts confirmed:
  - active `newari_v2` units: 5
  - lessons: 25
  - exercises: 175
  - lesson word-count sum: 70
  - XP sum: 322
  - checkpoints: 5
- Production publication safeguards remained active.
- Isolated project was removed with `down -v` after verification.

## 9. Curriculum integrity verification

Authoritative JSON counts verified:

- 5 units
- 25 lessons
- 175 exercises
- 70 vocabulary words
- 322 maximum first-completion XP
- 5 checkpoints
- Exercise distribution: 50 matchWords, 50 fillBlank, 25 translate,
  50 dialogueComplete

Loader validation passed.

## 10. Flutter analysis and tests

- `flutter analyze --no-pub`: no issues.
- Full `flutter test --no-pub`: 442/442 passed.
- Focused final academic polish suite: 7/7 passed.
- Affected auth/navigation/integration/Stage 4/Stage 5 focused run: 56/56
  passed before final full run.
- Final README copy expectations updated:
  - `test/welcome_screen_test.dart`
  - `test/language_selection_test.dart`
  Behavioral assertions for route transitions, course filtering, navigation and
  responsiveness were preserved.

## 11. Backend test results

Using disposable PostgreSQL database
`glossa_migration_verify_final_polish`:

- `py -m pytest tests -q`: 128 passed, 4 skipped, 17 subtests passed.
- New focused auth tests: 15 passed.
- PostgreSQL concurrency tests were included in the PostgreSQL-enabled run.

## 12. Exact skipped-test reasons

Four tests are skipped because the development API journey suite is
environment-gated:

- `test_full_curriculum_journey.py` requires `GLOSSA_DEV_API_URL` and
  `GLOSSA_DEV_DATABASE_URL`.
- Its persistence-after-restart test additionally requires a configured
  journey user email/password.
- No isolated live development API was intentionally attached to this final
  default backend run, so the suite was skipped rather than pointing at the
  development database.

This is not a test failure. The journey suite was separately verified in the
previous Stage 6 validation phase.

## 13. Remaining security and academic limitations

- Native Newari linguistic review remains outstanding.
- No audio/voice functionality exists.
- Offline lesson play is not implemented.
- Email ownership verification is not implemented.
- Password recovery and Google authentication are not implemented.
- HTTPS/TLS must be configured for public deployment.
- Distributed rate limiting requires production infrastructure.
- Measured device performance profiling is not claimed.

## 14. Confirmation that existing data was not modified

- Development database `glossa_dev` was not modified.
- No development user records were changed.
- All PostgreSQL verification used disposable databases.
- The isolated verification Compose volume was removed after use.

## 15. Confirmation that approved behavior remains unchanged

- No combat animation assets, frames, timing or choreography were changed.
- No victory animation asset was changed.
- The female Speaker static fallback was preserved.
- No curriculum content was changed.
- No XP formula, level threshold, replay policy, checkpoint threshold, hero
  evolution rule or hero-stat calculation was changed.
- The compact results, level-up and hero-evolution presentation was preserved.

## 16. Git status and diff summary

At final verification:

- Branch: `feature/university-submission-polish`.
- Modified tracked source: 15 files.
- New files: 6 files.
- `git diff --check`: no whitespace errors.
- New files also checked with `git diff --no-index --check`.
- No commits, pushes, merges, resets, stashes or branch switches.

## 17. Recovery pass (interrupted model correction)

### Welcome screen restoration

- Restored `lib/features/onboarding/screens/welcome_screen.dart` visual design
  from baseline `1574d158349efe9bfbabbc59b85675b4c77fc66e`.
- Restored original heading: "Hear the language of home."
- Restored original red circular play icon, thin separated waveform bars,
  white waveform container, decorative Newari text, spacing, buttons and
  composition.
- Replaced only the inaccurate subtitle with:
  "Short, interactive lessons that bring Nepal's languages closer to home."
- Preserved small-screen responsiveness by compressing waveform bar width only
  on very narrow widths through `LayoutBuilder`; standard appearance remains the
  approved baseline design.
- Restored `lib/features/authentication/widgets/auth_brand_header.dart` to the
  original visual branding (play icon, waveform style, heading/spacing) while
  keeping an accurate subtitle and not restoring native-speaker recording
  claims.

### Outstanding academic polish checks

- Hero evolution: verified as accurate. Backend class thresholds are
  Traveler 1-2, Speaker 3-4, Guardian 5-6, Master 7+ (`backend/app/progression.py`).
  Hero appearance resolves at levels 1/3/5/10 (`lib/core/widgets/hero_avatar.dart`).
  Character selection text remains accurate and unchanged.
- Leaderboard/family: no "Family" leaderboard label or family-membership UI was
  found in the leaderboard screen/backend. No terminology correction required.
- Login rate limiting: confirmed and fixed two issues.
  - Successful login no longer clears IP failure history for other-account
    guesses from the same client IP; it clears only the account key and releases
    the successful IP attempt token.
  - Login attempts are now acquired atomically (`acquire`) before password
    verification so concurrent requests cannot bypass the limit through a
    check-then-record gap.

### Battle health investigation (read-only)

- No battle code, health rules, lives, checkpoint logic, XP or animations were
  changed.
- Findings are reported in the final handoff with source references.

## 18. Physical-device acceptance checklist

Before final approval, verify:

1. Development stack starts on port 18002.
2. Health endpoint succeeds.
3. ADB reverse forwarding works.
4. New account registration and onboarding work.
5. Welcome/auth copy is accurate and has no Google button.
6. Welcome screen visual design matches the approved baseline.
7. Language selection shows only English-to-Newari.
8. Login throttles repeated failures and recovers.
9. Lesson flow, combat, results, XP and victory animations still work.
10. Failed checkpoint still shows retry, not victory.
11. Hero-update labels match actual progression.
12. Small-screen and large-text auth layouts do not overflow.
13. Backend token/security changes do not break normal login.

No physical-device approval is claimed on the owner's behalf.