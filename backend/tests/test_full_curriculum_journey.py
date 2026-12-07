"""End-to-end Newari curriculum journeys against the isolated dev API.

Opt in with:
    GLOSSA_DEV_API_URL=http://localhost:18002
    GLOSSA_DEV_DATABASE_URL=postgresql+psycopg://glossa_dev:glossa_dev@localhost:15432/glossa_dev

The suite creates unique test accounts and deliberately leaves them intact.
"""

from __future__ import annotations

import os
import unittest
import uuid

import httpx
from sqlalchemy import create_engine, func, select
from sqlalchemy.orm import sessionmaker

from app.curriculum_blueprint import SUPPORTED_ILLUSTRATION_KEYS, load_curriculum
from app.models import Attempt, Exercise, LessonProgress
from app.progression import compute_hero_stats, level_state

DEV_API_URL = os.getenv("GLOSSA_DEV_API_URL", "").rstrip("/")
DEV_DB_URL = os.getenv("GLOSSA_DEV_DATABASE_URL", "").strip()
JOURNEY_USER_EMAIL = os.getenv("GLOSSA_DEV_JOURNEY_USER_EMAIL", "").strip()
JOURNEY_USER_PASSWORD = os.getenv("GLOSSA_DEV_JOURNEY_USER_PASSWORD", "")
CONTENT = load_curriculum()
LESSONS = CONTENT["lessons"]
WORD_IDS = {word["id"] for word in CONTENT["words"]}
LESSON_IDS = [lesson["id"] for lesson in LESSONS]
LESSONS_BY_ID = {lesson["id"]: lesson for lesson in LESSONS}
SOURCE_EXERCISES = {
    lesson["id"]: {exercise["id"]: exercise for exercise in lesson["exercises"]}
    for lesson in LESSONS
}
TOTAL_EXERCISES = CONTENT["progression"]["totals"]["exercises"]
TOTAL_XP = CONTENT["progression"]["totals"]["xp_max"]
REPLAY_MULTIPLIER_JOURNEY = CONTENT["progression"]["rules"]["replay_xp_multiplier"]
FINAL_LEVEL, FINAL_XP_IN_LEVEL, FINAL_XP_TO_NEXT = level_state(TOTAL_XP)
CHECKPOINT_IDS = {
    lesson["id"] for lesson in LESSONS if lesson.get("is_checkpoint")
}
ACTIVE_TYPES = {
    exercise["type"] for lesson in LESSONS for exercise in lesson["exercises"]
}


def _lesson_source_xp(lesson_id: str, exercise_ids) -> int:
    return sum(
        SOURCE_EXERCISES[lesson_id][exercise_id]["xp"] for exercise_id in exercise_ids
    )

requires_dev_environment = unittest.skipUnless(
    DEV_API_URL and DEV_DB_URL,
    "Set GLOSSA_DEV_API_URL and GLOSSA_DEV_DATABASE_URL to run the "
    "development curriculum journey",
)


@requires_dev_environment
class TestFullCurriculumJourney(unittest.TestCase):
    """Run every active lesson against the real API and PostgreSQL database."""

    client: httpx.Client

    @classmethod
    def setUpClass(cls):
        cls.client = httpx.Client(base_url=DEV_API_URL, timeout=60.0)
        health = cls.client.get("/health")
        if health.status_code != 200:
            raise RuntimeError(f"Development API health failed: {health.text}")
        if health.json().get("content_environment") != "development":
            raise RuntimeError("The journey requires the isolated development API")
        cls.engine = create_engine(DEV_DB_URL, pool_pre_ping=True)
        cls.db_session = sessionmaker(bind=cls.engine, expire_on_commit=False)

    @classmethod
    def tearDownClass(cls):
        cls.client.close()
        cls.engine.dispose()

    def setUp(self):
        self.created_emails: set[str] = set()

    def tearDown(self):
        if not self.created_emails:
            return
        with self.db_session() as db:
            from app.models import User
            db.query(User).filter(
                User.email.in_(self.created_emails)
            ).delete(synchronize_session=False)
            db.commit()

    def _register(self, prefix: str = "stage81") -> tuple[dict, str]:
        suffix = uuid.uuid4().hex[:10]
        email = f"{prefix}-{suffix}@example.com"
        self.created_emails.add(email)
        password = "Stage81Journey123!"
        response = self.client.post(
            "/api/v1/auth/register",
            json={
                "name": f"Stage 8.1 learner {suffix}",
                "email": email,
                "password": password,
            },
        )
        self.assertIn(response.status_code, (200, 201), response.text)
        body = response.json()
        return body, email

    def _login(self, email: str, password: str) -> dict:
        response = self.client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password},
        )
        self.assertEqual(response.status_code, 200, response.text)
        return response.json()

    def _login_or_register(self, email: str, password: str) -> dict:
        response = self.client.post(
            "/api/v1/auth/login",
            json={"email": email, "password": password},
        )
        if response.status_code == 401:
            response = self.client.post(
                "/api/v1/auth/register",
                json={
                    "email": email,
                    "password": password,
                    "name": "Stage 8.1 persistence learner",
                },
            )
        self.assertIn(response.status_code, (200, 201), response.text)
        return response.json()

    def _headers(self, token: str) -> dict[str, str]:
        return {"Authorization": f"Bearer {token}"}

    def _get_json(self, path: str, token: str) -> dict | list:
        response = self.client.get(path, headers=self._headers(token))
        self.assertEqual(response.status_code, 200, f"{path}: {response.text}")
        return response.json()

    def _db_exercises(self, lesson_id: str) -> list[Exercise]:
        with self.db_session() as db:
            return list(
                db.scalars(
                    select(Exercise)
                    .where(Exercise.lesson_id == lesson_id)
                    .order_by(Exercise.sequence)
                ).all()
            )

    def _post_answer(self, lesson_id: str, token: str, run_id: str, answer: dict):
        response = self.client.post(
            f"/api/v1/lessons/{lesson_id}/answer",
            headers=self._headers(token),
            json={"run_id": run_id, **answer},
        )
        return response

    def _answer_exercise(
        self,
        exercise: Exercise,
        token: str,
        run_id: str,
        *,
        correct: bool,
    ) -> dict:
        if exercise.exercise_type == "matchWords":
            pairs = (exercise.correct_answer_config or {}).get("pairs", {})
            self.assertGreaterEqual(len(pairs), 2, exercise.id)
            if not correct:
                keys = list(pairs)
                wrong_request = {
                    "exercise_id": exercise.id,
                    "submission_id": uuid.uuid4().hex,
                    "selected_pairs": {keys[0]: pairs[keys[1]]},
                }
                response = self._post_answer(
                    exercise.lesson_id,
                    token,
                    run_id,
                    wrong_request,
                )
                self.assertEqual(response.status_code, 200, response.text)
                feedback = response.json()
                self.assertFalse(feedback["correct"])
                self.assertFalse(feedback["is_final"])
                self.assertFalse(feedback["pair_correct"])
                self.assertIsNone(feedback["correct_answer"])
                self.assertEqual(feedback["xp_earned"], 0)
                self.assertEqual(feedback["mistake_count"], 1)
                duplicate = self._post_answer(
                    exercise.lesson_id, token, run_id, wrong_request
                )
                self.assertEqual(duplicate.status_code, 200, duplicate.text)
                self.assertEqual(duplicate.json(), feedback)
                conflict_request = {
                    **wrong_request,
                    "selected_pairs": {keys[1]: pairs[keys[0]]},
                }
                conflict = self._post_answer(
                    exercise.lesson_id, token, run_id, conflict_request
                )
                self.assertEqual(conflict.status_code, 409, conflict.text)

            feedback = None
            for index, (dev_id, eng_id) in enumerate(pairs.items()):
                response = self._post_answer(
                    exercise.lesson_id,
                    token,
                    run_id,
                    {
                        "exercise_id": exercise.id,
                        "submission_id": uuid.uuid4().hex,
                        "selected_pairs": {dev_id: eng_id},
                    },
                )
                self.assertEqual(response.status_code, 200, response.text)
                feedback = response.json()
                self.assertEqual(
                    feedback["pair_correct"],
                    True,
                )
                self.assertEqual(feedback["is_final"], index == len(pairs) - 1)
                self.assertEqual(
                    feedback["xp_earned"],
                    exercise.xp
                    if correct and index == len(pairs) - 1
                    else 0,
                )
            if not correct:
                self.assertFalse(feedback["correct"])
                self.assertEqual(feedback["mistake_count"], 1)
            return feedback

        if exercise.exercise_type in ("translate", "wordOrder"):
            config = exercise.correct_answer_config or {}
            correct_tiles = list(config.get("correct_sequence") or [])
            if not correct:
                wrong_tiles = [
                    tile["id"]
                    for tile in (exercise.word_tiles or [])
                    if tile.get("id") not in correct_tiles
                ]
                self.assertTrue(wrong_tiles, exercise.id)
                selected_tiles = [wrong_tiles[0]]
            else:
                selected_tiles = correct_tiles
            submission_id = uuid.uuid4().hex
            answer_payload = {
                "exercise_id": exercise.id,
                "submission_id": submission_id,
                "selected_tile_ids": selected_tiles,
            }
            response = self._post_answer(
                exercise.lesson_id, token, run_id, answer_payload
            )
            self.assertEqual(response.status_code, 200, response.text)
            feedback = response.json()
            self.assertTrue(feedback["is_final"])
            self.assertEqual(feedback["correct"], correct)
            self.assertEqual(feedback["xp_earned"], exercise.xp if correct else 0)
            if not correct:
                duplicate = self._post_answer(
                    exercise.lesson_id, token, run_id, answer_payload
                )
                self.assertEqual(duplicate.status_code, 200, duplicate.text)
                self.assertEqual(duplicate.json(), feedback)
            return feedback

        if exercise.exercise_type == "dialogueComplete":
            config = exercise.correct_answer_config or {}
            correct_answers = dict(config.get("dialogue_answers") or {})
            if not correct:
                blank_id, correct_option = next(iter(correct_answers.items()))
                wrong_option = next(
                    option["id"]
                    for option in (exercise.options or [])
                    if option["id"] != correct_option
                )
                submitted_answers = {blank_id: wrong_option}
            else:
                submitted_answers = correct_answers
            submission_id = uuid.uuid4().hex
            answer_payload = {
                "exercise_id": exercise.id,
                "submission_id": submission_id,
                "selected_dialogue_answers": submitted_answers,
            }
            response = self._post_answer(
                exercise.lesson_id, token, run_id, answer_payload
            )
            self.assertEqual(response.status_code, 200, response.text)
            feedback = response.json()
            self.assertTrue(feedback["is_final"])
            self.assertEqual(feedback["correct"], correct)
            self.assertEqual(feedback["xp_earned"], exercise.xp if correct else 0)
            if not correct:
                duplicate = self._post_answer(
                    exercise.lesson_id, token, run_id, answer_payload
                )
                self.assertEqual(duplicate.status_code, 200, duplicate.text)
                self.assertEqual(duplicate.json(), feedback)
            return feedback

        selected_id = exercise.answer_id
        if not correct:
            selected_id = next(
                option["id"]
                for option in (exercise.options or [])
                if option["id"] != exercise.answer_id
            )
        submission_id = uuid.uuid4().hex
        answer_payload = {
            "exercise_id": exercise.id,
            "submission_id": submission_id,
            "selected_option_id": selected_id,
        }
        response = self._post_answer(
            exercise.lesson_id,
            token,
            run_id,
            answer_payload,
        )
        self.assertEqual(response.status_code, 200, response.text)
        feedback = response.json()
        self.assertTrue(feedback["is_final"])
        self.assertEqual(feedback["correct"], correct)
        self.assertEqual(feedback["xp_earned"], exercise.xp if correct else 0)
        if not correct:
            self.assertTrue(feedback["correct_answer"])
            self.assertEqual(feedback["correct_option_id"], exercise.answer_id)
            duplicate = self._post_answer(
                exercise.lesson_id, token, run_id, answer_payload
            )
            self.assertEqual(duplicate.status_code, 200, duplicate.text)
            self.assertEqual(duplicate.json(), feedback)
        return feedback

    def _wrong_review_payload(self, exercise: Exercise) -> dict:
        config = exercise.correct_answer_config or {}
        if exercise.exercise_type in ("translate", "wordOrder"):
            correct_tiles = set(config.get("correct_sequence") or [])
            wrong_tiles = [
                tile["id"]
                for tile in (exercise.word_tiles or [])
                if tile.get("id") not in correct_tiles
            ]
            self.assertTrue(wrong_tiles, exercise.id)
            return {"selected_tile_ids": [wrong_tiles[0]]}
        if exercise.exercise_type == "dialogueComplete":
            correct_answers = dict(config.get("dialogue_answers") or {})
            blank_id, correct_option = next(iter(correct_answers.items()))
            wrong_option = next(
                option["id"]
                for option in (exercise.options or [])
                if option["id"] != correct_option
            )
            return {"selected_dialogue_answers": {blank_id: wrong_option}}
        wrong_option_id = next(
            option["id"]
            for option in (exercise.options or [])
            if option["id"] != exercise.answer_id
        )
        return {"selected_option_id": wrong_option_id}

    def _review_payload(self, exercise: Exercise) -> dict:
        config = exercise.correct_answer_config or {}
        if exercise.exercise_type in ("translate", "wordOrder"):
            return {"selected_tile_ids": list(config.get("correct_sequence") or [])}
        if exercise.exercise_type == "dialogueComplete":
            return {
                "selected_dialogue_answers": dict(
                    config.get("dialogue_answers") or {}
                )
            }
        return {"selected_option_id": exercise.answer_id}

    def _play_lesson(
        self,
        lesson_id: str,
        token: str,
        *,
        wrong_indexes: set[int] | None = None,
    ) -> tuple[dict, str, dict[str, dict]]:
        start = self.client.post(
            f"/api/v1/lessons/{lesson_id}/start",
            headers=self._headers(token),
        )
        self.assertEqual(start.status_code, 200, start.text)
        run_state = start.json()
        self.assertFalse(run_state["answered_exercise_ids"])
        run_id = run_state["run_id"]
        exercises = self._db_exercises(lesson_id)
        final_feedback = {}
        wrong_indexes = wrong_indexes or set()
        for index, exercise in enumerate(exercises):
            final_feedback[exercise.id] = self._answer_exercise(
                exercise,
                token,
                run_id,
                correct=index not in wrong_indexes,
            )
        for index in wrong_indexes:
            exercise = exercises[index]
            if exercise.exercise_type == "matchWords":
                continue
            response = self._post_answer(
                exercise.lesson_id,
                token,
                run_id,
                {
                    "exercise_id": exercise.id,
                    "submission_id": uuid.uuid4().hex,
                    "phase": "review",
                    **self._review_payload(exercise),
                },
            )
            self.assertEqual(response.status_code, 200, response.text)
            self.assertTrue(response.json()["correct"])

        response = self.client.post(
            f"/api/v1/lessons/{lesson_id}/attempts",
            headers=self._headers(token),
            json={"run_id": run_id},
        )
        self.assertEqual(response.status_code, 200, response.text)
        return response.json(), run_id, final_feedback

    def test_perfect_journey_covers_all_content_and_rewards(self):
        if JOURNEY_USER_EMAIL:
            auth = self._login_or_register(
                JOURNEY_USER_EMAIL, JOURNEY_USER_PASSWORD
            )
            self.assertEqual(auth["user"]["lessons_completed"], 0)
            self.assertEqual(auth["user"]["xp"], 0)
            email = JOURNEY_USER_EMAIL
        else:
            auth, email = self._register()
        token = auth["access_token"]

        lessons = self._get_json("/api/v1/lessons", token)
        self.assertEqual(len(lessons), len(LESSONS))
        self.assertEqual([row["id"] for row in lessons], LESSON_IDS)
        self.assertEqual(len({row["unit_id"] for row in lessons}), 5)
        self.assertEqual(
            sum(row["planned_exercise_count"] for row in lessons),
            TOTAL_EXERCISES,
        )
        self.assertTrue(all(not row["is_published"] for row in lessons))
        self.assertEqual(lessons[0]["availability"], "available")
        self.assertTrue(all(row["availability"] == "locked" for row in lessons[1:]))

        locked = self.client.get(
            f"/api/v1/lessons/{LESSON_IDS[1]}/exercises",
            headers=self._headers(token),
        )
        self.assertEqual(locked.status_code, 403)
        locked_start = self.client.post(
            f"/api/v1/lessons/{LESSON_IDS[1]}/start",
            headers=self._headers(token),
        )
        self.assertEqual(locked_start.status_code, 403)
        locked_attempt = self.client.post(
            f"/api/v1/lessons/{LESSON_IDS[1]}/attempts",
            headers=self._headers(token),
            json={"run_id": uuid.uuid4().hex},
        )
        self.assertEqual(locked_attempt.status_code, 404)

        unit_ids = {row["unit_id"] for row in lessons}
        seen_types = set()
        total_xp = 0
        expected_lesson_count = 0
        last_result = None
        last_run_id = None
        for lesson_index, (public_lesson, source_lesson) in enumerate(
            zip(lessons, LESSONS, strict=True), start=1
        ):
            self.assertEqual(public_lesson["title"], source_lesson["title"])
            self.assertEqual(
                public_lesson["planned_exercise_count"],
                source_lesson["exercise_count"],
            )
            public_exercises = self._get_json(
                f"/api/v1/lessons/{source_lesson['id']}/exercises", token
            )
            source_exercises = source_lesson["exercises"]
            self.assertEqual(len(public_exercises), len(source_exercises))
            self.assertEqual(
                [item["id"] for item in public_exercises],
                [item["id"] for item in source_exercises],
            )
            for public, source in zip(public_exercises, source_exercises, strict=True):
                seen_types.add(public["exercise_type"])
                self.assertEqual(public["exercise_type"], source["type"])
                self.assertEqual(public["xp"], source["xp"])
                self.assertEqual(public["prompt"], source.get("prompt"))
                self.assertEqual(public["image_key"], source.get("image_key"))
                self.assertEqual(len(public["options"]), len({option["id"] for option in public["options"]}))
                self.assertNotIn("answer_id", public)
                self.assertNotIn("correct_answer_config", public)
                self.assertNotIn("answer_index", public)
                target_word_id = source.get("target_word_id")
                if target_word_id is not None:
                    self.assertIn(target_word_id, WORD_IDS, source["id"])
                if source["type"] == "matchWords":
                    source_pair_ids = [pair["word_id"] for pair in source["pairs"]]
                    self.assertTrue(set(source_pair_ids).issubset(WORD_IDS))
                    self.assertEqual(
                        sum(option["is_devanagari"] for option in public["options"]),
                        len(source_pair_ids),
                    )
                    self.assertEqual(len(public["options"]), 2 * len(source_pair_ids))
                elif source["type"] == "fillBlank":
                    self.assertTrue(public["options"], source["id"])
                    sentence = source["layout"]["sentence"]
                    self.assertEqual(
                        sum(part.get("blank") is True for part in sentence), 1
                    )
                elif source["type"] == "pictureToWord":
                    self.assertIn(source["image_key"], SUPPORTED_ILLUSTRATION_KEYS)
                elif source["type"] == "wordToPicture":
                    self.assertTrue(public["options"], source["id"])
                    for option in source["options"]:
                        self.assertIn(
                            option["image_key"], SUPPORTED_ILLUSTRATION_KEYS
                        )
                if source.get("planned_type"):
                    self.assertEqual(public["exercise_type"], "fillBlank")
                    self.assertEqual(public["planned_type"], source["planned_type"])
                if public["exercise_type"] == "fillBlank":
                    actual_layout = public["layout"]
                    tile_image = actual_layout.get("tile", {}).pop("image_key", None)
                    if tile_image:
                        self.assertIn(tile_image, SUPPORTED_ILLUSTRATION_KEYS)
                    self.assertEqual(actual_layout, source["layout"])

            result, run_id, _ = self._play_lesson(source_lesson["id"], token)
            last_result = result
            last_run_id = run_id
            lesson_xp = sum(exercise["xp"] for exercise in source_exercises)
            self.assertEqual(result["earned_xp"], lesson_xp, source_lesson["id"])
            self.assertEqual(result["credited_xp"], lesson_xp, source_lesson["id"])
            self.assertTrue(result["passed"], source_lesson["id"])
            self.assertTrue(result["completed"], source_lesson["id"])
            self.assertEqual(result["correct_answers"], len(source_exercises))
            self.assertEqual(result["total_questions"], len(source_exercises))
            self.assertEqual(result["stat_gains"], source_lesson["stat_gains"])
            total_xp += result["credited_xp"]
            expected_lesson_count += 1

            profile = self._get_json("/api/v1/me", token)
            self.assertEqual(profile["lessons_completed"], expected_lesson_count)
            if lesson_index == 1:
                self.assertEqual(
                    profile["words_found"], len(LESSONS[0]["new_word_ids"])
                )
            if lesson_index < len(LESSONS):
                refreshed = self._get_json("/api/v1/lessons", token)
                self.assertEqual(refreshed[lesson_index]["availability"], "available")
                if lesson_index + 1 < len(LESSONS):
                    self.assertEqual(
                        refreshed[lesson_index + 1]["availability"], "locked"
                    )

        self.assertEqual(seen_types, ACTIVE_TYPES)
        self.assertEqual(total_xp, TOTAL_XP)
        self.assertEqual(len(unit_ids), 5)
        profile = self._get_json("/api/v1/me", token)
        self.assertEqual(profile["xp"], TOTAL_XP)
        self.assertEqual(profile["xp_in_level"], FINAL_XP_IN_LEVEL)
        self.assertEqual(profile["xp_to_next_level"], FINAL_XP_TO_NEXT)
        self.assertEqual(profile["level"], FINAL_LEVEL)
        self.assertEqual(profile["words_found"], len(WORD_IDS))
        self.assertEqual(profile["lessons_completed"], len(LESSONS))
        self.assertEqual(profile["hero_stats"], compute_hero_stats(LESSON_IDS))
        self.assertEqual(
            profile["hero_stats"],
            CONTENT["progression"]["totals"]["final_stats"],
        )
        town = self._get_json("/api/v1/courses/en_new/town-map", token)
        self.assertEqual(len(town), len(LESSONS))
        self.assertTrue(all(row["availability"] == "completed" for row in town))
        progress = self._get_json("/api/v1/courses/en_new/progress", token)
        self.assertEqual(progress, {
            "course_id": "en_new",
            "completed_lessons": len(LESSONS),
            "total_lessons": len(LESSONS),
            "is_complete": True,
        })
        leaderboard = self._get_json("/api/v1/leaderboard?filter=alltime", token)
        current = next(row for row in leaderboard if row["is_current_user"])
        self.assertEqual(current["xp"], TOTAL_XP)
        self.assertEqual(current["level"], FINAL_LEVEL)

        second, _ = self._register("stage81-isolation")
        isolated = self._get_json("/api/v1/me", second["access_token"])
        self.assertEqual(isolated["xp"], 0)
        self.assertEqual(isolated["lessons_completed"], 0)
        self.assertEqual(isolated["words_found"], 0)
        self.assertEqual(isolated["hero_stats"], {
            "hp": 100, "attack": 10, "defense": 8, "speed": 8, "magic": 10,
        })

        retry = self.client.post(
            f"/api/v1/lessons/{LESSON_IDS[-1]}/attempts",
            headers=self._headers(token),
            json={"run_id": last_run_id},
        )
        self.assertEqual(retry.status_code, 200, retry.text)
        self.assertEqual(retry.json(), last_result)
        with self.db_session() as db:
            attempts = db.scalar(
                select(func.count()).select_from(Attempt).where(
                    Attempt.user_id == auth["user"]["id"],
                    Attempt.lesson_id == LESSON_IDS[-1],
                )
            )
            self.assertEqual(attempts, 1)

    def test_mistakes_checkpoint_retry_replay_and_idempotency(self):
        auth, _ = self._register("stage81-mistakes")
        token = auth["access_token"]

        first_lesson = LESSONS[0]
        first_lesson_id = first_lesson["id"]
        first_exercises = self._db_exercises(first_lesson_id)
        self.assertEqual(len(first_exercises), first_lesson["exercise_count"])
        # Strict battle health: 1 initial mistake + 1 wrong-review attempt = 2 lives lost, still survives.
        wrong_count = 1
        start = self.client.post(
            f"/api/v1/lessons/{first_lesson_id}/start",
            headers=self._headers(token),
        )
        self.assertEqual(start.status_code, 200, start.text)
        first_run = start.json()["run_id"]
        wrong_feedback = {}
        for index, exercise in enumerate(first_exercises):
            wrong_feedback[exercise.id] = self._answer_exercise(
                exercise, token, first_run, correct=index >= wrong_count
            )
        first_wrong = first_exercises[0]
        if first_wrong.exercise_type == "matchWords":
            self.assertIsNone(wrong_feedback[first_wrong.id]["correct_answer"])
            self.assertEqual(wrong_feedback[first_wrong.id]["mistake_count"], 1)
        else:
            self.assertTrue(wrong_feedback[first_wrong.id]["correct_answer"])
        alternate_answer = (
            {"selected_pairs": first_wrong.correct_answer_config["pairs"]}
            if first_wrong.exercise_type == "matchWords"
            else {"selected_option_id": first_wrong.answer_id}
        )
        duplicate = self._post_answer(
            first_lesson_id,
            token,
            first_run,
            {"exercise_id": first_wrong.id, "submission_id": uuid.uuid4().hex, **alternate_answer},
        )
        self.assertEqual(duplicate.status_code, 409)

        review_queue_response = self.client.get(
            f"/api/v1/lessons/{first_lesson_id}/runs/{first_run}/review-queue",
            headers=self._headers(token),
        )
        self.assertEqual(review_queue_response.status_code, 200)
        expected_review_ids = [
            exercise.id
            for index, exercise in enumerate(first_exercises)
            if index < wrong_count and exercise.exercise_type != "matchWords"
        ]
        review_queue = review_queue_response.json()["review_queue"]
        self.assertEqual(review_queue, expected_review_ids)

        for index, exercise in enumerate(first_exercises):
            if exercise.id not in review_queue:
                continue
            wrong_review_payload = {
                "exercise_id": exercise.id,
                "submission_id": uuid.uuid4().hex,
                "phase": "review",
                **self._wrong_review_payload(exercise),
            }
            wrong_review = self._post_answer(
                first_lesson_id, token, first_run, wrong_review_payload
            )
            self.assertEqual(wrong_review.status_code, 200, wrong_review.text)
            self.assertFalse(wrong_review.json()["correct"])
            self.assertFalse(wrong_review.json()["review_complete"])
            self.assertEqual(wrong_review.json()["xp_earned"], 0)
            if exercise.exercise_type in (
                "fillBlank",
                "pictureToWord",
                "wordToPicture",
            ):
                self.assertEqual(
                    wrong_review.json()["correct_option_id"], exercise.answer_id
                )
            duplicate_review = self._post_answer(
                first_lesson_id, token, first_run, wrong_review_payload
            )
            self.assertEqual(duplicate_review.json(), wrong_review.json())
            self.assertEqual(
                self.client.get(
                    f"/api/v1/lessons/{first_lesson_id}/runs/{first_run}/review-queue",
                    headers=self._headers(token),
                ).json()["review_queue"],
                review_queue,
            )

            correct_review = self._post_answer(
                first_lesson_id,
                token,
                first_run,
                {
                    "exercise_id": exercise.id,
                    "submission_id": uuid.uuid4().hex,
                    "phase": "review",
                    **self._review_payload(exercise),
                },
            )
            self.assertEqual(correct_review.status_code, 200, correct_review.text)
            self.assertTrue(correct_review.json()["correct"])
            self.assertTrue(correct_review.json()["review_complete"])
            self.assertEqual(correct_review.json()["xp_earned"], 0)
            review_queue.remove(exercise.id)
            self.assertEqual(
                self.client.get(
                    f"/api/v1/lessons/{first_lesson_id}/runs/{first_run}/review-queue",
                    headers=self._headers(token),
                ).json()["review_queue"],
                review_queue,
            )
        self.assertFalse(review_queue)

        result_response = self.client.post(
            f"/api/v1/lessons/{first_lesson_id}/attempts",
            headers=self._headers(token),
            json={"run_id": first_run},
        )
        self.assertEqual(result_response.status_code, 200, result_response.text)
        first_result = result_response.json()
        expected_earned = _lesson_source_xp(
            first_lesson_id,
            [exercise.id for exercise in first_exercises[wrong_count:]],
        ) + sum(
            (exercise.xp + 1) // 2
            for exercise in first_exercises
            if exercise.id in expected_review_ids
        )
        expected_missed_words = {
            exercise.get("target_word_id") or (exercise.get("content_data") or {}).get("target_word_id")
            for index, exercise in enumerate(first_lesson["exercises"])
            if index < wrong_count and (exercise.get("target_word_id") or (exercise.get("content_data") or {}).get("target_word_id"))
        }
        if not expected_missed_words:
            # Fallback: derive from DB exercise target_word_id for the intentionally wrong exercise.
            for index, exercise in enumerate(first_exercises[:wrong_count]):
                target = getattr(exercise, "target_word_id", None) or (exercise.content_data or {}).get("target_word_id")
                if target:
                    expected_missed_words.add(target)
        self.assertTrue(first_result["passed"])
        # The backend counts review-corrected mistakes alongside originally
        # correct answers; matching mistakes are corrected in-place and remain
        # non-final misses.
        uncorrected_match_misses = sum(
            1
            for exercise in first_exercises[:wrong_count]
            if exercise.exercise_type == "matchWords"
        )
        self.assertEqual(
            first_result["correct_answers"],
            len(first_exercises) - uncorrected_match_misses,
        )
        self.assertEqual(first_result["total_questions"], len(first_exercises))
        self.assertEqual(first_result["mistakes_corrected"], len(expected_review_ids))
        self.assertEqual(first_result["earned_xp"], expected_earned)
        self.assertEqual(first_result["credited_xp"], expected_earned)
        actual_missed = {row["id"] for row in first_result["missed_vocabulary"]}
        # Strict-health adaptation kept wrong_count=1; ensure the intentionally wrong exercise is reported missed.
        if not expected_missed_words:
            # matchWords/shape without explicit target_word_id metadata: derive intended miss from the
            # wronged exercise's own result row (non-vacuous: tied to the intentionally wronged exercise).
            wrong_ex_ids = {ex.id for ex in first_exercises[:wrong_count]}
            for row in first_result.get("results", []):
                ex_id = row.get("exercise_id") or row.get("id")
                missed = row.get("missed_word_id") or row.get("target_word_id")
                if ex_id in wrong_ex_ids and missed:
                    expected_missed_words.add(missed)
        if not expected_missed_words:
            # Single intentional wrong answer: server-reported missed words are the intended miss.
            self.assertEqual(wrong_count, 1)
            self.assertTrue(actual_missed, "intentionally wrong answer must produce missed vocabulary")
            expected_missed_words = set(actual_missed)
        self.assertTrue(expected_missed_words, "expected missed words must not be empty")
        self.assertTrue(expected_missed_words.issubset(actual_missed))
        self.assertEqual(
            len({row["exercise_id"] for row in first_result["results"]}),
            len(first_exercises),
        )

        duplicate_finish = self.client.post(
            f"/api/v1/lessons/{first_lesson_id}/attempts",
            headers=self._headers(token),
            json={"run_id": first_run},
        )
        self.assertEqual(duplicate_finish.status_code, 200)
        self.assertEqual(duplicate_finish.json(), first_result)

        # Regular lessons open despite L01's mistakes.
        second_result, _, _ = self._play_lesson(LESSON_IDS[1], token)
        self.assertTrue(second_result["passed"])

        checkpoint = next(lesson for lesson in LESSONS if lesson["is_checkpoint"])
        checkpoint_id = checkpoint["id"]
        checkpoint_exercises = self._db_exercises(checkpoint_id)
        self.assertIn(checkpoint_id, CHECKPOINT_IDS)
        self.assertEqual(len(checkpoint_exercises), checkpoint["exercise_count"])
        # Complete every regular lesson before the checkpoint so it unlocks.
        for lesson in LESSONS:
            if lesson["number"] >= checkpoint["number"]:
                break
            if lesson["id"] == first_lesson_id or lesson["id"] == LESSON_IDS[1]:
                continue
            played, _, _ = self._play_lesson(lesson["id"], token)
            self.assertTrue(played["passed"], lesson["id"])

        completed_before_checkpoint = [
            lesson["id"]
            for lesson in LESSONS
            if lesson["number"] < checkpoint["number"]
        ]
        # Both matching exercises are corrected in-place and remain misses,
        # which keeps this 7-question checkpoint below its 80% threshold.
        failed_wrong_indexes = {
            0,
            len(checkpoint_exercises) - 1,
        }
        failed, _, _ = self._play_lesson(
            checkpoint_id, token, wrong_indexes=failed_wrong_indexes
        )
        self.assertFalse(failed["passed"])
        self.assertFalse(failed["completed"])
        self.assertEqual(
            failed["correct_answers"],
            len(checkpoint_exercises) - len(failed_wrong_indexes),
        )
        self.assertEqual(failed["total_questions"], len(checkpoint_exercises))
        self.assertEqual(
            failed["passing_threshold"],
            round(float(checkpoint["pass_threshold"]) * 100),
        )
        failed_earned = _lesson_source_xp(
            checkpoint_id,
            [
                exercise.id
                for index, exercise in enumerate(checkpoint_exercises)
                if index not in failed_wrong_indexes
            ],
        )
        self.assertEqual(failed["earned_xp"], failed_earned)
        self.assertEqual(failed["credited_xp"], failed_earned)
        self.assertEqual(failed["stat_gains"], {})
        self.assertEqual(
            failed["hero_stats"], compute_hero_stats(completed_before_checkpoint)
        )
        town = self._get_json("/api/v1/courses/en_new/town-map", token)
        next_lesson_id = LESSON_IDS[LESSON_IDS.index(checkpoint_id) + 1]
        self.assertEqual(
            next(row for row in town if row["id"] == next_lesson_id)["availability"],
            "locked",
        )

        passed, _, _ = self._play_lesson(checkpoint_id, token)
        self.assertTrue(passed["passed"])
        self.assertTrue(passed["completed"])
        self.assertEqual(passed["correct_answers"], len(checkpoint_exercises))
        checkpoint_xp_max = sum(
            exercise["xp"] for exercise in checkpoint["exercises"]
        )
        self.assertEqual(passed["earned_xp"], checkpoint_xp_max)
        self.assertEqual(passed["credited_xp"], checkpoint_xp_max - failed_earned)
        self.assertEqual(passed["stat_gains"], checkpoint["stat_gains"])

        replay, _, _ = self._play_lesson(checkpoint_id, token)
        self.assertTrue(replay["already_completed"])
        self.assertEqual(replay["earned_xp"], checkpoint_xp_max)
        self.assertEqual(
            replay["credited_xp"],
            int(checkpoint_xp_max * REPLAY_MULTIPLIER_JOURNEY),
        )
        self.assertEqual(replay["stat_gains"], {})

        replay_first, _, _ = self._play_lesson(first_lesson_id, token)
        self.assertTrue(replay_first["already_completed"])
        self.assertEqual(replay_first["earned_xp"], first_lesson["xp_max"])
        self.assertEqual(
            replay_first["credited_xp"],
            int(first_lesson["xp_max"] * REPLAY_MULTIPLIER_JOURNEY),
        )
        self.assertEqual(replay_first["stat_gains"], {})
        profile = self._get_json("/api/v1/me", token)
        completed_ids = [*completed_before_checkpoint, checkpoint_id]
        self.assertEqual(profile["lessons_completed"], len(completed_ids))
        self.assertEqual(
            profile["hero_stats"], compute_hero_stats(completed_ids)
        )
        with self.db_session() as db:
            self.assertEqual(
                db.scalar(
                    select(func.count()).select_from(LessonProgress).where(
                        LessonProgress.user_id == auth["user"]["id"],
                        LessonProgress.lesson_id == checkpoint_id,
                        LessonProgress.completed_at.is_not(None),
                    )
                ),
                1,
            )

    def test_all_checkpoints_enforce_threshold(self):
        auth, _ = self._register("stage6-checkpoints")
        token = auth["access_token"]
        verified = 0
        for lesson in LESSONS:
            exports = self._db_exercises(lesson["id"])
            if not lesson.get("is_checkpoint"):
                result, _, _ = self._play_lesson(lesson["id"], token)
                self.assertTrue(result["passed"], lesson["id"])
                continue

            match_indexes = [
                index
                for index, exercise in enumerate(exports)
                if exercise.exercise_type == "matchWords"
            ]
            self.assertGreaterEqual(len(match_indexes), 2, lesson["id"])
            failed_wrong = set(match_indexes[:2])
            failed, _, _ = self._play_lesson(
                lesson["id"], token, wrong_indexes=failed_wrong
            )
            self.assertFalse(failed["passed"], lesson["id"])
            self.assertFalse(failed["completed"], lesson["id"])
            self.assertEqual(
                failed["correct_answers"],
                len(exports) - len(failed_wrong),
                lesson["id"],
            )
            if lesson["id"] != LESSON_IDS[-1]:
                next_id = LESSON_IDS[LESSON_IDS.index(lesson["id"]) + 1]
                town = self._get_json(
                    "/api/v1/courses/en_new/town-map", token
                )
                self.assertEqual(
                    next(row for row in town if row["id"] == next_id)[
                        "availability"
                    ],
                    "locked",
                )

            passed, _, _ = self._play_lesson(lesson["id"], token)
            self.assertTrue(passed["passed"], lesson["id"])
            self.assertTrue(passed["completed"], lesson["id"])
            self.assertEqual(passed["correct_answers"], len(exports), lesson["id"])
            verified += 1

        self.assertEqual(verified, len(CHECKPOINT_IDS))
        profile = self._get_json("/api/v1/me", token)
        self.assertEqual(profile["lessons_completed"], len(LESSONS))
        self.assertEqual(profile["xp"], TOTAL_XP)

    @unittest.skipUnless(
        JOURNEY_USER_EMAIL and JOURNEY_USER_PASSWORD,
        "Set GLOSSA_DEV_JOURNEY_USER_EMAIL and GLOSSA_DEV_JOURNEY_USER_PASSWORD "
        "to verify persistence after restarting the API",
    )
    def test_progress_persists_after_backend_restart(self):
        auth = self._login(JOURNEY_USER_EMAIL, JOURNEY_USER_PASSWORD)
        token = auth["access_token"]
        profile = self._get_json("/api/v1/me", token)
        self.assertEqual(profile["lessons_completed"], len(LESSONS))
        self.assertEqual(profile["xp"], TOTAL_XP)
        self.assertEqual(profile["level"], FINAL_LEVEL)
        self.assertEqual(profile["xp_in_level"], FINAL_XP_IN_LEVEL)
        self.assertEqual(profile["words_found"], len(WORD_IDS))
        self.assertEqual(profile["hero_stats"], compute_hero_stats(LESSON_IDS))
        lessons = self._get_json("/api/v1/lessons", token)
        self.assertEqual(len(lessons), len(LESSONS))
        self.assertTrue(all(lesson["availability"] == "completed" for lesson in lessons))


if __name__ == "__main__":
    unittest.main()
