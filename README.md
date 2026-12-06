<div align="center">

# Glossa

### Hear the language of home.

An RPG-style mobile app for learning heritage languages. Every lesson is a battle, every correct answer is an attack, and every word you learn goes into your inventory. The first course teaches **Newari (Nepal Bhasa)** to English speakers.

![Flutter](https://img.shields.io/badge/Flutter-Riverpod-02569B?logo=flutter&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?logo=fastapi&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)
![Status](https://img.shields.io/badge/status-in%20development-orange)

[Features](#features) ·
[Screenshots](#screenshots) ·
[Quick start](#quick-start) ·
[Architecture](#architecture) ·
[API](#api-reference) ·
[Testing](#testing) ·
[Roadmap](#roadmap)

<br>

<img src="docs/screenshots/07-town-map.jpg" width="170" alt="Town map" />
<img src="docs/screenshots/14-match-progress.jpg" width="170" alt="Battle lesson" />
<img src="docs/screenshots/10-hero-profile.jpg" width="170" alt="Hero profile" />
<img src="docs/screenshots/19-lesson-complete.jpg" width="170" alt="Lesson complete" />

</div>

---

## Table of contents

- [About](#about)
- [Features](#features)
- [Screenshots](#screenshots)
- [Tech stack](#tech-stack)
- [Architecture](#architecture)
- [Quick start](#quick-start)
- [Configuration](#configuration)
- [Curriculum and content](#curriculum-and-content)
- [Game and progression rules](#game-and-progression-rules)
- [API reference](#api-reference)
- [Database](#database)
- [Project structure](#project-structure)
- [Testing](#testing)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [Contributors](#contributors)
- [License](#license)

## About

Many heritage languages have few polished learning tools. Glossa lowers the barrier by wrapping short, structured lessons in a game: you choose a hero, travel a town map of lessons, and defeat an enemy in each one by answering vocabulary and phrase exercises correctly.

Glossa is a multi-service project:

| Part | Description |
| --- | --- |
| **Mobile and desktop app** | Flutter client with a pixel-art RPG interface, sprite-sheet and Lottie animations. |
| **API** | FastAPI service that owns accounts, answer validation, XP, streaks and the leaderboard. |
| **Database** | PostgreSQL 16, with schema managed by Alembic migrations. |
| **Curriculum** | A JSON curriculum (`newari_lessons_content.json`) that is validated and seeded into the database. |

> **Content notice.** The Newari vocabulary in this repository is compiled from `newari_vocabulary.xlsx` and is marked **unverified**. Lessons are flagged `is_published = false` in the curriculum metadata until a native speaker has reviewed them. No Newari phrases are invented: exercises that need a verified phrase are kept in a planned backlog instead. Please treat the current content as a prototype.

## Features

**Learning**
- **Battle-style lessons.** Each lesson is a fight against an enemy (Sand Scorpion, Green Slime, and more). Correct answers deal damage and earn XP.
- **Four exercise types in the live curriculum:** match words, fill in the blank, translate (tile-based), and dialogue completion. `wordOrder` and picture exercises are supported by the engine but not used by the current lessons.
- **Mistake review ("Rematch").** Wrong answers are replayed once at the end of the lesson; a corrected answer earns half XP.
- **Devanagari with romanization.** Words show the Newari script plus a pronunciation guide (e.g. *subhāy*) using the bundled Noto Sans Devanagari font.
- **Word inventory.** Every discovered word is collected, filterable by unit, with progress toward the 70-word course.

**Game layer**
- **Town map.** A winding lesson path per unit with locked, current and cleared nodes.
- **Hero and stats.** Pick a boy or girl hero. HP, Attack, Defense, Speed and Magic grow as lessons are completed for the first time. Gear unlocks at levels 3, 5 and 10.
- **XP, levels and daily streaks.** Level thresholds scale with each level; replays award reduced XP.
- **Leaderboard.** Weekly and all-time rankings with a podium for the top three.

**Platform**
- **Accounts.** Email and password sign-up and login. Passwords are hashed with Argon2, sessions use JWT access tokens, and the token is stored with the platform secure-storage plugin.
- **Server-authoritative scoring.** Answers, XP and completion are validated by the API, not the client.
- **Cross-platform targets.** Android, iOS, web, Windows, macOS and Linux project scaffolds are included. Android is the primary tested target.

## Screenshots

### Onboarding

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01-welcome.jpg" width="190" /><br /><sub><b>Welcome</b></sub></td>
    <td align="center"><img src="docs/screenshots/02-new-game.jpg" width="190" /><br /><sub><b>New game</b></sub></td>
    <td align="center"><img src="docs/screenshots/03-load-game.jpg" width="190" /><br /><sub><b>Load game</b></sub></td>
    <td align="center"><img src="docs/screenshots/04-select-character.jpg" width="190" /><br /><sub><b>Select character</b></sub></td>
    <td align="center"><img src="docs/screenshots/05-choose-language.jpg" width="190" /><br /><sub><b>Choose language</b></sub></td>
  </tr>
</table>

### Town, progress and social

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/06-entering-town.jpg" width="190" /><br /><sub><b>Loading the town</b></sub></td>
    <td align="center"><img src="docs/screenshots/07-town-map.jpg" width="190" /><br /><sub><b>Town map</b></sub></td>
    <td align="center"><img src="docs/screenshots/08-town-map-cleared.jpg" width="190" /><br /><sub><b>Unit cleared</b></sub></td>
    <td align="center"><img src="docs/screenshots/09-leaderboard.jpg" width="190" /><br /><sub><b>Leaderboard</b></sub></td>
    <td align="center"><img src="docs/screenshots/10-hero-profile.jpg" width="190" /><br /><sub><b>Hero profile</b></sub></td>
  </tr>
</table>

### Battle lessons

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/12-battle-start.jpg" width="190" /><br /><sub><b>Battle begins</b></sub></td>
    <td align="center"><img src="docs/screenshots/13-match-select.jpg" width="190" /><br /><sub><b>Match a pair</b></sub></td>
    <td align="center"><img src="docs/screenshots/14-match-progress.jpg" width="190" /><br /><sub><b>Matching progress</b></sub></td>
    <td align="center"><img src="docs/screenshots/15-translate-feedback.jpg" width="190" /><br /><sub><b>Translate with feedback</b></sub></td>
    <td align="center"><img src="docs/screenshots/16-match-complete.jpg" width="190" /><br /><sub><b>All pairs matched</b></sub></td>
  </tr>
</table>

### Review and rewards

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/17-review-rematch.jpg" width="190" /><br /><sub><b>Rematch (review)</b></sub></td>
    <td align="center"><img src="docs/screenshots/18-victory.jpg" width="190" /><br /><sub><b>Victory</b></sub></td>
    <td align="center"><img src="docs/screenshots/19-lesson-complete.jpg" width="190" /><br /><sub><b>Lesson summary</b></sub></td>
    <td align="center"><img src="docs/screenshots/11-inventory.jpg" width="190" /><br /><sub><b>Word inventory</b></sub></td>
  </tr>
</table>

## Tech stack

| Layer | Technology |
| --- | --- |
| Client | Flutter (Dart `^3.13.5`), `flutter_riverpod` (state), `go_router` (navigation), `http`, `flutter_secure_storage`, `lottie` |
| Fonts and assets | Nunito, Noto Sans Devanagari, pixel-art sprites, sprite-sheet and Lottie JSON animations |
| API | Python 3.12, FastAPI, Uvicorn, Pydantic Settings |
| Data | SQLAlchemy 2, Alembic, PostgreSQL 16 (psycopg 3) |
| Auth | Argon2 password hashing (`pwdlib`), JWT (`PyJWT`, HS256) |
| Tooling | Docker, Docker Compose, pytest, `flutter_test` |

## Architecture

```mermaid
flowchart LR
    subgraph Client["Flutter app"]
        UI["Screens and widgets<br/>(features/*)"] --> State["Riverpod providers"]
        State --> Repo["Repositories<br/>(shared/repositories)"]
        Repo --> Secure["Secure token storage"]
    end

    Repo -- "HTTPS / JSON<br/>Bearer JWT" --> API

    subgraph Backend["Docker Compose"]
        API["FastAPI<br/>app/main.py"] --> Engine["Exercise engine<br/>+ progression rules"]
        API --> ORM["SQLAlchemy models"]
        ORM --> DB[("PostgreSQL 16")]
        Seed["seed.py"] --> DB
        Curr["newari_lessons_content.json<br/>newari_vocabulary.xlsx"] --> Seed
    end
```

**Design principles**

- **The server is the source of truth.** The client submits answers; the API validates them, computes XP and updates progress, so scores cannot be forged client-side.
- **Content as data.** The curriculum lives in JSON, is validated on load (`curriculum_blueprint.py`) and seeded idempotently. Progression constants such as the level curve and stat gains are read from the same file.
- **Feature-first client.** Flutter code is organised by feature (`town`, `lessons`, `profile`, ...) with shared models, providers and repositories.
- **Reproducible backend.** `docker compose up` brings up the database, applies migrations, seeds content and starts the API.

## Quick start

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel) with a device, emulator or desktop target
- [Docker Engine](https://docs.docker.com/engine/install/) and the Docker Compose plugin
- Git

On Windows 11 with a USB-connected Android phone, follow the [Windows setup guide](docs/WINDOWS_SETUP.md), which includes a one-command start script.

### 1. Clone

```sh
git clone https://github.com/triyog-shrestha/glossa.git
cd glossa
```

### 2. Start the API and database

```sh
docker compose up --build
```

On first start, Compose builds the API image, waits for PostgreSQL to be healthy, applies Alembic migrations, seeds the lessons and starts the API. Data persists in the `glossa_pgdata` Docker volume.

Verify it is running:

| URL | Expected |
| --- | --- |
| `http://localhost:8000/health` | `{"status":"ok"}` |
| `http://localhost:8000/docs` | Interactive Swagger UI |

### 3. Run the app

In a second terminal:

```sh
flutter pub get
flutter run
```

### 4. Stop

Press **Ctrl+C** in the Compose terminal, or run `docker compose down`. Restart later with `docker compose up`.

### Choosing the API address

The app picks a default API address per target and can be overridden with `API_BASE_URL`.

| Flutter target | Default API address |
| --- | --- |
| Linux, macOS or Windows desktop | `http://127.0.0.1:8000` |
| Android emulator | `http://10.0.2.2:8000` |
| Physical phone | Set manually (see below) |

For a physical phone on the same network, use your computer's LAN IP:

```sh
flutter run --dart-define=API_BASE_URL=http://192.168.1.23:8000
```

Verify by opening `http://192.168.1.23:8000/health` in the phone's browser. If it fails, check that both devices share a network and that the firewall allows inbound traffic on port `8000`. For USB debugging, `adb reverse tcp:8000 tcp:8000` lets the phone reach the API at `127.0.0.1:8000`. For a deployed backend, point `API_BASE_URL` at its HTTPS origin.

### Isolated development stack

`docker-compose.dev.yml` runs a separate project (`glossa-dev`) with its own database volume, so experiments never touch your main data:

| | Main stack | Dev stack |
| --- | --- | --- |
| Compose file | `docker-compose.yml` | `docker-compose.dev.yml` |
| API port | `8000` | `18002` |
| PostgreSQL port | `5432` | `15432` |

```sh
docker compose -f docker-compose.dev.yml up --build -d
```

## Configuration

### API environment variables

| Variable | Default (Compose) | Description |
| --- | --- | --- |
| `DATABASE_URL` | `postgresql+psycopg://glossa:glossa@db:5432/glossa` | SQLAlchemy connection string |
| `JWT_SECRET` | `local-development-secret-change-before-deployment` | Token signing secret. **Must be changed for any deployment.** |
| `CORS_ORIGINS` | `*` | Allowed origins. Restrict in production. |

Set them in your shell or a `.env` file next to `docker-compose.yml`.

### App build-time variables

| Dart define | Description |
| --- | --- |
| `API_BASE_URL` | Base URL of the API, e.g. `http://192.168.1.23:8000` |

### Local database access

> These credentials are for local development only.

| Setting | Value |
| --- | --- |
| Host / Port | `localhost` / `5432` |
| Database | `glossa` |
| Username / Password | `glossa` / `glossa` |

```sh
docker compose exec db psql -U glossa -d glossa   # \dt lists tables, \q exits
```

To wipe all local accounts and progress (irreversible):

```sh
docker compose down -v
```

## Curriculum and content

The English → Newari course is defined in `newari_lessons_content.json` and currently contains:

| Metric | Count |
| --- | --- |
| Units | 5 (Greetings, Family, Numbers & Colors, Food & Drinks, Home & Routines) |
| Lessons | 25 (5 per unit, ending in a checkpoint) |
| Vocabulary words | 70 |
| Exercises | 175 (50 match words, 50 fill in the blank, 50 dialogue complete, 25 translate) |
| Max XP | 322 |

**Exercise types**

| Type | Description | Used in curriculum |
| --- | --- | --- |
| `matchWords` | Pair Devanagari words with English meanings | Yes |
| `fillBlank` | Choose the word that completes the sentence | Yes |
| `translate` | Build the answer from word tiles | Yes |
| `dialogueComplete` | Complete a short exchange | Yes |
| `wordOrder` | Arrange scrambled words | Supported, not yet used |
| `pictureToWord` / `wordToPicture` | Image-based recognition | Supported, not yet used |

**Adding or changing content**

1. Edit `newari_lessons_content.json` (and `backend/seed.py` data if applicable). Every lesson and exercise needs a stable ID, and lessons must be added before the exercises that reference them.
2. The seeder inserts missing records but does **not** overwrite existing ones with the same ID.
3. For table or column changes, add an Alembic migration in `backend/migrations/versions/`.
4. Do not add Newari phrases that a native speaker has not verified. Use the planned backlog in the JSON `meta` section for anything pending review.

Further planning notes live in [`newari_course_plan.md`](newari_course_plan.md) and [`content/newari_stage8_gaps.json`](content/newari_stage8_gaps.json).

## Game and progression rules

These values come from the `progression` section of the curriculum file and are enforced by `backend/app/progression.py`.

| Rule | Value |
| --- | --- |
| Starting stats | HP 100, Attack 10, Defense 8, Speed 8, Magic 10 |
| Stat growth | Added the first time each lesson is completed; replays add nothing |
| XP for a correct first answer | Full exercise XP |
| XP for a corrected review answer | Half, rounded up |
| Replay XP multiplier | 0.25 |
| Checkpoint pass threshold | 80% |
| XP to go from level *n* to *n+1* | `100 + 25 × (n − 1)` |
| Streak | Increments on consecutive-day activity, otherwise resets to 1 |
| Gear unlocks | Levels 3, 5 and 10 |

## API reference

Base URL: `http://localhost:8000`. Interactive docs: `/docs`. Authenticated endpoints expect `Authorization: Bearer <token>`.

| Method | Endpoint | Purpose |
| --- | --- | --- |
| `GET` | `/health` | Service health check |
| `POST` | `/api/v1/auth/register` | Create an account |
| `POST` | `/api/v1/auth/login` | Log in and receive an access token |
| `GET` | `/api/v1/me` | Current user profile, XP, level, streak |
| `PATCH` | `/api/v1/me` | Update display name, hero (`hero_index` 0 or 1) or language |
| `GET` | `/api/v1/me/inventory` | Discovered vocabulary |
| `PUT` | `/api/v1/users/me/active-course` | Set the active course |
| `GET` | `/api/v1/languages` | Available languages |
| `GET` | `/api/v1/courses` | Available courses |
| `GET` | `/api/v1/courses/{course_id}/units` | Units in a course |
| `GET` | `/api/v1/courses/{course_id}/town-map` | Lesson path with lock state |
| `GET` | `/api/v1/courses/{course_id}/progress` | Course progress |
| `GET` | `/api/v1/lessons` | List lessons |
| `GET` | `/api/v1/lessons/{lesson_id}/exercises` | Exercises for a lesson |
| `POST` | `/api/v1/lessons/{lesson_id}/answer` | Submit and validate an answer |
| `GET` | `/api/v1/lessons/{lesson_id}/runs/{run_id}/review-queue` | Mistakes to replay |
| `POST` | `/api/v1/lessons/{lesson_id}/abandon` | Abandon an in-progress run |
| `POST` | `/api/v1/lessons/{lesson_id}/attempts` | Complete a lesson and receive rewards |
| `GET` | `/api/v1/leaderboard?filter=weekly\|alltime` | Weekly (default) or all-time rankings |

Accounts require a valid email address and a password of at least eight characters. For exact request and response schemas, use the Swagger UI.

## Database

PostgreSQL schema managed with Alembic (`backend/migrations/versions/`, currently 12 revisions).

| Table | Purpose |
| --- | --- |
| `languages`, `courses`, `units` | Course structure |
| `lessons`, `exercises` | Lesson content |
| `vocabulary_entries`, `lesson_vocabulary` | Words and their lesson links |
| `users` | Accounts, XP, streak, active course |
| `lesson_runs`, `exercise_submissions` | Per-run answer tracking |
| `lesson_progress`, `lesson_completions`, `attempts` | Progress and rewards |

Apply migrations manually from `backend/` with `alembic upgrade head`.

## Project structure

```text
glossa/
├── lib/                     # Flutter app
│   ├── app/                 #   Router, shell, theme (colors, typography)
│   ├── core/                #   Animation, motion, constants, reusable widgets
│   ├── features/            #   authentication, onboarding, character, town,
│   │                        #   lessons, leaderboard, profile, progression
│   └── shared/              #   Models, providers, repositories
├── backend/                 # FastAPI service
│   ├── app/                 #   main, models, schemas, security, exercise_engine,
│   │                        #   progression, curriculum_blueprint, vocabulary_importer
│   ├── migrations/          #   Alembic revisions
│   ├── tests/               #   pytest suite
│   └── seed.py              #   Idempotent content seeding
├── assets/                  # Sprites, enemies, heroes, animations, fonts, branding
├── test/                    # Flutter widget and regression tests
├── docs/                    # Screenshots and extra guides
├── scripts/                 # Windows start and diagnostic scripts
├── content/                 # Curriculum gap notes
├── newari_lessons_content.json   # Authoritative curriculum
├── newari_vocabulary.xlsx        # Source vocabulary (unverified)
├── docker-compose.yml            # Main stack
└── docker-compose.dev.yml        # Isolated development stack
```

## Testing

**Backend** (from `backend/`):

```sh
pip install -r requirements-test.txt
pytest
```

Most tests run against an isolated in-memory SQLite database. Concurrency tests that need PostgreSQL are skipped unless one is configured.

**Flutter** (from the repository root):

```sh
flutter test
flutter analyze
```

The Flutter suite covers navigation, authentication, exercise logic, combat and sprite animation assets, enemy mapping, curriculum coverage and responsive layouts on small screens.

## Roadmap

The items below are drawn from notes in this repository and are not commitments.

- [ ] **Native-speaker review** of all Newari content, then publish lessons
- [ ] **Audio.** Recordings of native speakers (the app's tagline promises them; audio coverage is currently `none`)
- [ ] **Google sign-in.** The button is present in the sign-up screen as a placeholder; login is planned with Firebase
- [ ] **Richer phrase exercises**: `translate`, `wordOrder` and `dialogueComplete` for the backlog of planned phrases
- [ ] **Units 6 to 10** to complete the 10-unit course structure
- [ ] **Family groups.** The "Family" leaderboard currently includes all users
- [ ] **More courses**, such as Nepali → Newari, and additional heritage languages
- [ ] **Hardened deployment**: HTTPS, restricted CORS, managed secrets, CI pipeline

## Contributing

1. Fork the repository and create a branch, e.g. `feature/my-change`.
2. Make your changes. Add or update tests for behavior changes.
3. Run `pytest` in `backend/` and `flutter test` at the root.
4. For schema changes, add an Alembic migration rather than editing existing ones.
5. Open a pull request describing the change and how you tested it.

Content contributions from fluent Newari speakers are especially welcome.

## Contributors

- [@triyog-shrestha](https://github.com/triyog-shrestha)
- [@Prakritsigdel](https://github.com/Prakritsigdel)
- [@anupraana-bit](https://github.com/anupraana-bit)

## License

No license file is currently included in this repository, which means all rights are reserved by default. Add a `LICENSE` file (for example MIT or Apache-2.0) to define how others may use the code.

---

<div align="center">
<sub>Built to keep heritage languages alive, one battle at a time.</sub>
</div>
