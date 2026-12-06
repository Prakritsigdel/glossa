# Glossa

Glossa is a gamified multilingual language-learning platform focused initially on languages spoken in Nepal. The first fully implemented course is **English → Newari**. Additional courses are planned but are not currently available.

The system combines:

- A Flutter/Dart mobile frontend.
- Riverpod for application state.
- GoRouter for navigation.
- A FastAPI/Python REST API.
- PostgreSQL persistence through SQLAlchemy models and Alembic migrations.
- Curriculum-driven lessons, checkpoints, review, XP, hero progression and leaderboard data.
- RPG combat presentation built around the approved sprite-sheet animation engine.

## Current scope

Implemented and verified:

- Account registration, login, logout and JWT-protected API access.
- English → Newari as the only selectable playable course.
- 5 units, 25 lessons and 175 exercises.
- 70 curriculum vocabulary words.
- 322 maximum first-completion curriculum XP.
- 5 checkpoint lessons with an 80% pass threshold.
- Matching, fill-in-the-blank, translation and dialogue exercises.
- Mistake review with the existing reward policy.
- Backend-authoritative XP, levels, hero stats, hero class and unlock state.
- Town map, lesson runner, combat, results, level-up, hero upgrade, profile, vocabulary inventory and leaderboard screens.
- Approved victory celebrations and female Speaker static fallback.
- Input validation, idempotent attempt submission and account isolation.
- Login throttling, JWT production validation and local development/production separation.

Not implemented:

- Additional Nepal language courses.
- Audio, voice, pronunciation or speech recording.
- Offline lesson play.
- Email ownership verification, password recovery or Google authentication.
- Family/party membership or challenges.
- Commercial production deployment hardening.

## Architecture

```text
Flutter mobile app
  -> Riverpod state notifier
  -> BackendApi repository
  -> FastAPI REST API under /api/v1
  -> SQLAlchemy models
  -> PostgreSQL
```

Key project areas:

- `lib/features/authentication`
- `lib/features/character`
- `lib/features/onboarding`
- `lib/features/lessons`
- `lib/features/progression`
- `lib/features/town`
- `lib/features/profile`
- `lib/features/leaderboard`
- `lib/core/animation`
- `lib/core/motion`
- `lib/shared/providers`
- `lib/shared/repositories`
- `backend/app`
- `backend/migrations`
- `backend/tests`

Important source files:

- `lib/main.dart`
- `lib/app/router/app_router.dart`
- `lib/shared/providers/game_state_provider.dart`
- `lib/shared/repositories/backend_api.dart`
- `lib/features/lessons/widgets/battle_combat.dart`
- `lib/features/lessons/widgets/combat_animation_registry.dart`
- `lib/features/lessons/widgets/victory_asset_registry.dart`
- `backend/app/main.py`
- `backend/app/curriculum_blueprint.py`
- `backend/app/progression.py`
- `backend/app/security.py`
- `backend/app/rate_limit.py`

## Requirements

- Flutter SDK stable channel.
- Android SDK and Platform-Tools.
- JDK 17 for Android builds.
- Docker Engine and Compose plugin.
- Git.
- Python 3.12 for backend scripts outside Docker.

## Development installation

The approved development workflow uses the isolated development Compose project on port `18002`.

Start Docker Desktop first. Then run:

```powershell
docker compose -f docker-compose.dev.yml up --build -d
curl.exe http://localhost:18002/health
```

Expected health response is JSON with:

```json
{"status":"ok","content_environment":"development","provisional_content":true}
```

The development content environment explicitly exposes provisional curriculum content for testing. It does not make the curriculum linguistically verified.

### Physical Android device with ADB reverse

Connect the phone with USB debugging enabled and run:

```powershell
adb devices
adb reverse tcp:18002 tcp:18002
flutter pub get
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:18002
```

Alternative host-IP configuration:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.x.x:18002
```

Replace `192.168.x.x` with the computer's LAN IP. The phone must be able to reach that IP.

### Swagger documentation

After the development backend starts:

```text
http://localhost:18002/docs
```

### Stop development stack

```powershell
docker compose -f docker-compose.dev.yml stop
```

Do not run `down -v` unless you intend to delete the disposable development database volume.

## Production compose configuration

The main Compose file is intended for a controlled deployment configuration.

Generate a strong JWT secret, for example:

```powershell
python -c "import secrets; print(secrets.token_urlsafe(48))"
```

Never commit the generated secret. Start the production Compose stack with the secret available to Compose:

```powershell
$env:JWT_SECRET = "<generated-secret>"
docker compose up --build -d
```

Rules:

- Production startup rejects a missing, empty, default or weak JWT secret.
- `CORS_ORIGINS` must be restricted to trusted origins in production.
- Public deployment must use HTTPS/TLS.
- In-memory login rate limiting is process-local. Distributed deployments require shared rate-limiting infrastructure.
- Docker Compose startup mounts the curriculum and dialogue JSON required by seeding.
- Production publication safeguards remain active. The provisional curriculum is not published for production play.

## Testing

Use these commands from the project root unless noted.

Flutter analysis and tests:

```powershell
flutter analyze --no-pub
flutter test --no-pub
```

Backend SQLite and default tests:

```powershell
cd backend
py -m pytest tests -q
```

PostgreSQL concurrency tests require an isolated disposable database. Do not use the development database for destructive testing.

```powershell
$env:GLOSSA_TEST_POSTGRES_URL = "postgresql+psycopg://<user>:<password>@localhost:<port>/<disposable-db>"
cd backend
py -m pytest tests/test_stage6_postgres_concurrency.py -q
```

Full learner journey integration tests also require an isolated API and database environment. They are intentionally skipped unless the corresponding environment variables are set.

### Latest verified results

During the final academic polish verification pass:

- `flutter analyze --no-pub`: no issues.
- `flutter test --no-pub`: 442/442 passed.
- `flutter test --no-pub test/final_academic_polish_test.dart`: 7/7 passed.
- `py -m pytest tests -q` with `GLOSSA_TEST_POSTGRES_URL` pointed at a
  disposable PostgreSQL database: 128 passed, 4 skipped, 17 subtests passed.
- `py -m pytest tests/test_stage6_postgres_concurrency.py -q` is included in
  that PostgreSQL-enabled run and adds its concurrency subtests.
- `flutter test --no-pub test/stage4_victory_celebrations_test.dart
  test/lesson_battle_animation_test.dart`: 39/39 passed in the earlier focused
  verification set and remains part of the full run.

The four backend skips are environment-gated development API/journey tests and
were intentionally skipped because no isolated development API URL was set for
that run.

## Known limitations

- Only English → Newari is implemented.
- The curriculum is structurally complete but provisional and has not received qualified native-speaker linguistic verification.
- There are no audio, pronunciation or voice lessons.
- Offline lesson play is not implemented.
- Email ownership verification is not implemented.
- Password recovery and Google authentication are not implemented.
- Leaderboard filters are weekly and all-time. There is no family or party membership system.
- Female Speaker uses the accepted static victory fallback.
- iOS physical-device testing has not been verified.
- Measured mobile performance profiling is not claimed.
- Public production deployment hardening remains incomplete.
- Later hero classes require additional replay XP under the current curriculum.

## Future roadmap

Planned Nepal language courses may include:

- Maithili.
- Tharu.
- Tamang.
- Additional languages after qualified curriculum and linguistic review.

Other possible future work:

- Native-speaker audio and pronunciation.
- Account management and password recovery.
- Email verification.
- Offline practice and review caching.
- Reminders and study schedules.
- Expanded family or group leaderboard functionality.
- Cloud production deployment.

These are planned features, not current functionality.

## Academic scope note

The original project proposal or marking rubric was not available in this repository, so no claim is made here about the exact original requirement list. The implementation was narrowed to a demonstrable, technically verifiable MVP because of academic development constraints.

No linguistic validation, user evaluation or educational-effectiveness study is claimed.