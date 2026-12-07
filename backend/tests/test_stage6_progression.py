"""Progression, per-answer feedback, and reward tests for the active curriculum."""

import unittest
import uuid
from datetime import datetime, timezone
from math import ceil, floor

from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from app.config import settings
from app.curriculum_blueprint import CURRICULUM_VERSION, load_curriculum, seed_curriculum
from app.database import Base
from app.main import app, current_user, db_session
from app.models import (
    Course,
    Exercise,
    Language,
    Lesson,
    LessonCompletion,
    LessonProgress,
    Unit,
    User,
)
from app.progression import compute_hero_stats, exercise_xp_earned, level_state

CONTENT = load_curriculum()
LESSONS = CONTENT["lessons"]
LESSONS_BY_ID = {lesson["id"]: lesson for lesson in LESSONS}
LESSON_IDS = [lesson["id"] for lesson in LESSONS]
TOTAL_EXERCISES = CONTENT["progression"]["totals"]["exercises"]
TOTAL_XP = CONTENT["progression"]["totals"]["xp_max"]
REPLAY_MULTIPLIER = CONTENT["progression"]["rules"]["replay_xp_multiplier"]


def _source_xp(lesson_id: str, exercises) -> int:
    source = {item["id"]: item for item in LESSONS_BY_ID[lesson_id]["exercises"]}
    return sum(source[exercise.id]["xp"] for exercise in exercises)


class TestNewProgression(unittest.TestCase):
    def setUp(self):
        self.engine = create_engine(
            "sqlite://",
            connect_args={"check_same_thread": False},
            poolclass=StaticPool,
        )
        Base.metadata.create_all(self.engine)
        self.Session = sessionmaker(bind=self.engine, expire_on_commit=False)
        with self.Session() as db:
            db.add_all(
                [
                    Language(
                        id="en",
                        name_english="English",
                        name_native="English",
                        script="Latin",
                    ),
                    Language(
                        id="new",
                        name_english="Newari",
                        name_native="Newari",
                        script="Devanagari",
                    ),
                    Course(
                        id="en_new",
                        source_language_id="en",
                        target_language_id="new",
                        name="English to Newari",
                        is_published=True,
                        is_active=True,
                    ),
                ]
            )
            db.flush()
            seed_curriculum(db)
            self.user = User(
                id=1,
                name="Synthetic learner",
                email="progression@example.com",
                password_hash="unused",
                active_course_id="en_new",
            )
            db.add(self.user)
            db.commit()

        self.original_environment = settings.content_environment
        settings.content_environment = "development"
        app.dependency_overrides[db_session] = self._db_override
        app.dependency_overrides[current_user] = self._current_user
        self.client = TestClient(app)

    def tearDown(self):
        self.client.close()
        app.dependency_overrides.pop(db_session, None)
        app.dependency_overrides.pop(current_user, None)
        settings.content_environment = self.original_environment
        self.engine.dispose()

    def _db_override(self):
        db = self.Session()
        try:
            yield db
        finally:
            db.close()

    def _current_user(self):
        with self.Session() as db:
            return db.get(User, self.user.id)

    def _exercises(self, lesson_id):
        with self.Session() as db:
            return list(
                db.scalars(
                    select(Exercise)
                    .where(Exercise.lesson_id == lesson_id)
                    .order_by(Exercise.sequence)
                )
            )

    def _selection_payload(self, exercise, correct=True):
        """Build a type-specific selection payload for the active curriculum.

        The curriculum now mixes option answers (fillBlank), tile answers
        (translate) and dialogue answers (dialogueComplete), so every test
        helper has to answer the exercise in its own format.
        """
        payload = {
            "submission_id": uuid.uuid4().hex,
            "exercise_id": exercise.id,
        }
        if exercise.exercise_type == "translate":
            tile_ids = [tile["id"] for tile in exercise.word_tiles]
            correct_sequence = list(
                exercise.correct_answer_config["correct_sequence"]
            )
            if correct:
                payload["selected_tile_ids"] = correct_sequence
            else:
                wrong = [tile for tile in tile_ids if tile not in correct_sequence]
                payload["selected_tile_ids"] = wrong[:1] or correct_sequence
            return payload
        if exercise.exercise_type == "dialogueComplete":
            answers = dict(exercise.correct_answer_config["dialogue_answers"])
            if not correct:
                blank_id = next(iter(answers))
                wrong = next(
                    option["id"]
                    for option in exercise.options
                    if option["id"] != answers[blank_id]
                )
                answers[blank_id] = wrong
            payload["selected_dialogue_answers"] = answers
            return payload
        selected_id = exercise.answer_id
        if not correct:
            selected_id = next(
                option["id"]
                for option in exercise.options
                if option["id"] != exercise.answer_id
            )
        payload["selected_option_id"] = selected_id
        return payload

    def _answer_exercise(self, exercise, run_id, correct=True):
        if exercise.exercise_type == "matchWords":
            correct_pairs = exercise.correct_answer_config["pairs"]
            if not correct:
                ids = list(correct_pairs)
                selected = {ids[0]: correct_pairs[ids[1]]}
                wrong = self.client.post(
                    f"/api/v1/lessons/{exercise.lesson_id}/answer",
                    json={
                        "run_id": run_id,
                        "submission_id": uuid.uuid4().hex,
                        "exercise_id": exercise.id,
                        "selected_pairs": selected,
                    },
                )
                if wrong.status_code != 200:
                    return wrong
                response = wrong
            else:
                response = None
            response = None
            for devanagari_id, english_id in correct_pairs.items():
                response = self.client.post(
                    f"/api/v1/lessons/{exercise.lesson_id}/answer",
                    json={
                        "run_id": run_id,
                        "submission_id": uuid.uuid4().hex,
                        "exercise_id": exercise.id,
                        "selected_pairs": {devanagari_id: english_id},
                    },
                )
                if response.status_code != 200:
                    return response
            return response

        payload = self._selection_payload(exercise, correct)
        return self.client.post(
            f"/api/v1/lessons/{exercise.lesson_id}/answer",
            json={"run_id": run_id, **payload},
        )

    def _review_exercise(self, exercise, run_id, *, correct=True):
        payload = self._selection_payload(exercise, correct)
        return self.client.post(
            f"/api/v1/lessons/{exercise.lesson_id}/answer",
            json={"run_id": run_id, "phase": "review", **payload},
        )

    def _start_run(self, lesson_id):
        response = self.client.post(f"/api/v1/lessons/{lesson_id}/start")
        self.assertEqual(response.status_code, 200, response.text)
        return response.json()["run_id"]

    def _complete_run(self, lesson_id, correct_count=None, correct_predicate=None):
        exercises = self._exercises(lesson_id)
        run_id = self._start_run(lesson_id)
        final_feedback = {}

        def is_correct(exercise, index):
            if correct_predicate is not None:
                return bool(correct_predicate(exercise, index))
            return correct_count is None or index < correct_count

        for index, exercise in enumerate(exercises):
            response = self._answer_exercise(
                exercise, run_id, is_correct(exercise, index)
            )
            self.assertEqual(response.status_code, 200, response.text)
            final_feedback[exercise.id] = response.json()
        for index, exercise in enumerate(exercises):
            if (
                not is_correct(exercise, index)
                and exercise.exercise_type != "matchWords"
            ):
                response = self._review_exercise(exercise, run_id)
                self.assertEqual(response.status_code, 200, response.text)
        result = self.client.post(
            f"/api/v1/lessons/{lesson_id}/attempts", json={"run_id": run_id}
        )
        self.assertEqual(result.status_code, 200, result.text)
        return result.json(), run_id, final_feedback

    def _complete_prerequisites(self, lesson_ids):
        with self.Session() as db:
            for lesson_id in lesson_ids:
                db.add(
                    LessonProgress(
                        user_id=self.user.id,
                        lesson_id=lesson_id,
                        completed_at=datetime.now(timezone.utc),
                    )
                )
            db.commit()

    def test_town_and_lesson_payloads_are_dynamic_and_hide_answers(self):
        lessons = self.client.get("/api/v1/lessons")
        self.assertEqual(lessons.status_code, 200)
        self.assertEqual(len(lessons.json()), len(LESSONS))
        self.assertEqual(
            sum(row["planned_exercise_count"] for row in lessons.json()),
            TOTAL_EXERCISES,
        )
        town = self.client.get("/api/v1/courses/en_new/town-map")
        self.assertEqual(town.status_code, 200)
        rows = town.json()
        self.assertEqual(len(rows), len(LESSONS))
        self.assertEqual(rows[0]["availability"], "available")
        self.assertEqual(rows[-1]["availability"], "locked")
        self.assertTrue(all(not row["is_published"] for row in rows))

        exercises = self.client.get("/api/v1/lessons/L01/exercises")
        self.assertEqual(exercises.status_code, 200)
        first_payloads = exercises.json()
        self.assertEqual(
            len(first_payloads), len(LESSONS_BY_ID["L01"]["exercises"])
        )
        self._complete_prerequisites(LESSON_IDS[:-1])
        payloads = []
        for lesson in lessons.json():
            response = self.client.get(
                f"/api/v1/lessons/{lesson['id']}/exercises"
            )
            self.assertEqual(response.status_code, 200, response.text)
            payloads.extend(response.json())
        self.assertEqual(len(payloads), TOTAL_EXERCISES)
        self.assertEqual(
            {row["exercise_type"] for row in payloads},
            {"matchWords", "fillBlank", "translate", "dialogueComplete"},
        )
        self.assertTrue(
            all(
                "answer_id" not in row and "correct_answer_config" not in row
                for row in payloads
            )
        )

    def test_mistakes_complete_non_checkpoint_lesson_and_replay_rewards_once(self):
        lesson_id = "L01"
        lesson_source = LESSONS_BY_ID[lesson_id]
        exercises = self._exercises(lesson_id)
        self.assertEqual(len(exercises), lesson_source["exercise_count"])
        # Strict health: 3 wrong answers defeats the run, so use 2 wrong answers
        # to exercise the "mistakes + review + completion" path while surviving.
        wrong_count = 2
        wrong_feedback = {}
        run_id = self._start_run(lesson_id)
        for index, exercise in enumerate(exercises):
            response = self._answer_exercise(
                exercise, run_id, correct=index >= wrong_count
            )
            self.assertEqual(response.status_code, 200, response.text)
            wrong_feedback[exercise.id] = response.json()
        self.assertTrue(
            all(
                not wrong_feedback[exercise.id]["correct"]
                and (
                    wrong_feedback[exercise.id]["correct_answer"]
                    or exercise.exercise_type == "matchWords"
                )
                for exercise in exercises[:wrong_count]
            )
        )
        for exercise in exercises[:wrong_count]:
            if exercise.exercise_type != "matchWords":
                reviewed = self._review_exercise(exercise, run_id)
                self.assertEqual(reviewed.status_code, 200, reviewed.text)
                self.assertTrue(reviewed.json()["correct"])

        result_response = self.client.post(
            f"/api/v1/lessons/{lesson_id}/attempts", json={"run_id": run_id}
        )
        self.assertEqual(result_response.status_code, 200, result_response.text)
        result = result_response.json()
        # A corrected mistake counts as mastered and earns half of its XP,
        # exactly as the authoritative curriculum rules describe.
        expected_earned = sum(
            exercise_xp_earned(
                source["xp"],
                correct=index >= wrong_count,
                # Matching mistakes are corrected inside the lesson and never
                # earn review XP.
                review_corrected=(
                    index < wrong_count
                    and source["type"] != "matchWords"
                ),
            )
            for index, source in enumerate(lesson_source["exercises"])
        )
        expected_missed_words = {
            exercise["target_word_id"]
            for index, exercise in enumerate(lesson_source["exercises"])
            if index < wrong_count and exercise.get("target_word_id")
        }
        self.assertTrue(result["passed"])
        self.assertEqual(result["earned_xp"], expected_earned)
        self.assertEqual(result["credited_xp"], expected_earned)
        self.assertEqual(result["xp_max"], lesson_source["xp_max"])
        # A matching mistake is corrected inside the lesson and stays wrong;
        # every other mistake can be corrected during the review.
        wrong_matching = sum(
            1
            for index, source in enumerate(lesson_source["exercises"])
            if index < wrong_count and source["type"] == "matchWords"
        )
        self.assertEqual(result["correct_answers"], len(exercises) - wrong_matching)
        self.assertEqual(result["mistakes_corrected"], wrong_count - wrong_matching)
        self.assertEqual(
            result["mastered_exercises"], len(exercises) - wrong_matching
        )
        self.assertEqual(
            {row["id"] for row in result["missed_vocabulary"]},
            expected_missed_words,
        )
        for index, exercise in enumerate(exercises):
            row = result["results"][index]
            if index < wrong_count:
                self.assertFalse(row["correct"])
                if exercise.exercise_type != "matchWords":
                    self.assertTrue(row["correct_answer"])
            else:
                self.assertTrue(row["correct"])
                self.assertIsNone(row["correct_answer"])

        duplicate = self.client.post(
            f"/api/v1/lessons/{lesson_id}/attempts", json={"run_id": run_id}
        )
        self.assertEqual(duplicate.status_code, 200)
        self.assertEqual(duplicate.json(), result)
        profile = self.client.get("/api/v1/me").json()
        self.assertEqual(profile["xp"], expected_earned)
        self.assertEqual(profile["lessons_completed"], 1)
        self.assertEqual(profile["words_found"], len(lesson_source["new_word_ids"]))
        self.assertEqual(profile["hero_stats"], compute_hero_stats([lesson_id]))

        replay, _, _ = self._complete_run(lesson_id)
        self.assertTrue(replay["already_completed"])
        self.assertEqual(replay["earned_xp"], lesson_source["xp_max"])
        self.assertEqual(
            replay["credited_xp"], floor(lesson_source["xp_max"] * REPLAY_MULTIPLIER)
        )
        self.assertEqual(replay["stat_gains"], {})
        profile_after_replay = self.client.get("/api/v1/me").json()
        self.assertEqual(
            profile_after_replay["xp"],
            expected_earned + floor(lesson_source["xp_max"] * REPLAY_MULTIPLIER),
        )
        self.assertEqual(profile_after_replay["lessons_completed"], 1)
        self.assertEqual(
            profile_after_replay["words_found"],
            len(lesson_source["new_word_ids"]),
        )
        with self.Session() as db:
            self.assertEqual(
                db.query(LessonCompletion)
                .filter_by(user_id=self.user.id, lesson_id=lesson_id)
                .count(),
                1,
            )

    def test_matching_mistakes_retry_pairs_without_answer_sheet_or_xp(self):
        match_lesson = next(
            lesson
            for lesson in LESSONS
            if any(
                exercise["type"] == "matchWords"
                for exercise in lesson["exercises"]
            )
        )
        self._complete_prerequisites(
            [
                lesson["id"]
                for lesson in LESSONS
                if lesson["number"] < match_lesson["number"]
            ]
        )
        lesson_exercises = self._exercises(match_lesson["id"])
        exercise = next(
            item
            for item in lesson_exercises
            if item.exercise_type == "matchWords"
        )
        pairs = exercise.correct_answer_config["pairs"]
        dev_ids = list(pairs)
        english_ids = list(pairs.values())
        run_id = self._start_run(match_lesson["id"])

        def submit(pair, submission_id):
            return self.client.post(
                f"/api/v1/lessons/{exercise.lesson_id}/answer",
                json={
                    "run_id": run_id,
                    "submission_id": submission_id,
                    "exercise_id": exercise.id,
                    "selected_pairs": pair,
                },
            )

        first_id = uuid.uuid4().hex
        first = submit({dev_ids[0]: english_ids[1]}, first_id)
        self.assertEqual(first.status_code, 200, first.text)
        self.assertFalse(first.json()["pair_correct"])
        self.assertFalse(first.json()["is_final"])
        self.assertIsNone(first.json()["correct_answer"])
        self.assertEqual(first.json()["mistake_count"], 1)
        self.assertEqual(submit({dev_ids[0]: english_ids[1]}, first_id).json(), first.json())

        reused_id = submit({dev_ids[1]: english_ids[2]}, first_id)
        self.assertEqual(reused_id.status_code, 409)
        second = submit({dev_ids[1]: english_ids[0]}, uuid.uuid4().hex)
        self.assertEqual(second.status_code, 200, second.text)
        self.assertEqual(second.json()["mistake_count"], 2)
        self.assertEqual(len(second.json()["matched_pairs"]), 0)

        final = None
        for dev_id, english_id in pairs.items():
            final = submit({dev_id: english_id}, uuid.uuid4().hex)
            self.assertEqual(final.status_code, 200, final.text)
        self.assertIsNotNone(final)
        self.assertTrue(final.json()["pair_correct"])
        self.assertTrue(final.json()["is_final"])
        self.assertFalse(final.json()["correct"])
        self.assertEqual(final.json()["xp_earned"], 0)
        self.assertEqual(final.json()["mistake_count"], 2)
        self.assertIsNone(final.json()["correct_answer"])
        self.assertEqual(final.json()["matched_pairs"], pairs)

        run_id_for_rest = run_id
        for remaining in lesson_exercises:
            if remaining.id == exercise.id:
                continue
            response = self._answer_exercise(remaining, run_id_for_rest)
            self.assertEqual(response.status_code, 200, response.text)
        attempt = self.client.post(
            f"/api/v1/lessons/{match_lesson['id']}/attempts", json={"run_id": run_id}
        )
        self.assertEqual(attempt.status_code, 200, attempt.text)
        matching_result = next(
            row
            for row in attempt.json()["results"]
            if row["exercise_id"] == exercise.id
        )
        self.assertEqual(matching_result["mistake_count"], 2)
        self.assertIsNone(matching_result["correct_answer"])
        self.assertFalse(matching_result["correct"])

    def test_single_answer_retry_is_idempotent_and_returns_correct_option_id(self):
        exercise = next(
            item
            for item in self._exercises("L01")
            if item.exercise_type == "fillBlank"
        )
        wrong_option = next(
            option["id"]
            for option in exercise.options
            if option["id"] != exercise.answer_id
        )
        run_id = self._start_run("L01")
        submission_id = uuid.uuid4().hex
        payload = {
            "run_id": run_id,
            "submission_id": submission_id,
            "exercise_id": exercise.id,
            "selected_option_id": wrong_option,
        }
        path = f"/api/v1/lessons/{exercise.lesson_id}/answer"
        response = self.client.post(path, json=payload)
        self.assertEqual(response.status_code, 200, response.text)
        feedback = response.json()
        self.assertFalse(feedback["correct"])
        self.assertEqual(feedback["correct_option_id"], exercise.answer_id)
        self.assertTrue(feedback["correct_answer"]["newari"])
        self.assertTrue(feedback["correct_answer"]["romanization"])
        self.assertEqual(self.client.post(path, json=payload).json(), feedback)

        changed = {**payload, "selected_option_id": exercise.answer_id}
        self.assertEqual(self.client.post(path, json=changed).status_code, 409)

    def test_tile_and_dialogue_answers_are_idempotent_per_submission_id(self):
        exercises = self._exercises("L01")
        translate = next(
            item for item in exercises if item.exercise_type == "translate"
        )
        dialogue = next(
            item for item in exercises if item.exercise_type == "dialogueComplete"
        )
        run_id = self._start_run("L01")
        path = f"/api/v1/lessons/{translate.lesson_id}/answer"

        tile_payload = self._selection_payload(translate, correct=False)
        tile_payload["run_id"] = run_id
        first = self.client.post(path, json=tile_payload)
        self.assertEqual(first.status_code, 200, first.text)
        self.assertFalse(first.json()["correct"])
        # The same submission id returns the same feedback instead of
        # answering twice.
        self.assertEqual(
            self.client.post(path, json=tile_payload).json(), first.json()
        )
        # A different answer under the same submission id is rejected.
        changed = self._selection_payload(translate, correct=True)
        changed["run_id"] = run_id
        changed["submission_id"] = tile_payload["submission_id"]
        self.assertEqual(self.client.post(path, json=changed).status_code, 409)

        dialogue_payload = self._selection_payload(dialogue, correct=False)
        dialogue_payload["run_id"] = run_id
        first_dialogue = self.client.post(path, json=dialogue_payload)
        self.assertEqual(first_dialogue.status_code, 200, first_dialogue.text)
        self.assertFalse(first_dialogue.json()["correct"])
        self.assertEqual(
            self.client.post(path, json=dialogue_payload).json(),
            first_dialogue.json(),
        )

    def test_start_replaces_an_unfinished_run_and_keeps_a_reviewed_one(self):
        exercises = self._exercises("L01")
        incorrect = next(
            item for item in exercises if item.exercise_type != "matchWords"
        )
        run_id = self._start_run("L01")
        for exercise in exercises:
            response = self._answer_exercise(
                exercise, run_id, correct=exercise.id != incorrect.id
            )
            self.assertEqual(response.status_code, 200, response.text)

        # An unfinished run is temporary session state: starting the lesson
        # again replaces it instead of restoring half a lesson.
        restarted = self.client.post("/api/v1/lessons/L01/start").json()
        self.assertNotEqual(restarted["run_id"], run_id)
        self.assertEqual(restarted["answered_exercise_ids"], [])
        self.assertEqual(restarted["review_queue"], [])

        # A run whose corrections are finished is preserved so the completion
        # request can still be sent after an app restart.
        reviewed_run_id = self._start_run("L01")
        for exercise in exercises:
            response = self._answer_exercise(
                exercise, reviewed_run_id, correct=exercise.id != incorrect.id
            )
            self.assertEqual(response.status_code, 200, response.text)
        review = self._review_exercise(incorrect, reviewed_run_id)
        self.assertEqual(review.status_code, 200, review.text)
        resumed = self.client.post("/api/v1/lessons/L01/start").json()
        self.assertEqual(resumed["run_id"], reviewed_run_id)
        self.assertTrue(resumed["needs_completion"])
        self.assertEqual(resumed["review_queue"], [])
        self.assertEqual(len(resumed["answered_exercise_ids"]), len(exercises))

    def test_review_is_required_resumable_and_does_not_change_first_attempt_score(self):
        exercises = self._exercises("L01")
        incorrect = next(item for item in exercises if item.exercise_type != "matchWords")
        run_id = self._start_run("L01")
        for exercise in exercises:
            response = self._answer_exercise(
                exercise, run_id, correct=exercise.id != incorrect.id
            )
            self.assertEqual(response.status_code, 200, response.text)

        # The pending correction stays readable through the review queue, so
        # the app can show the review again after a reconnect.
        queue_state = self.client.get(
            f"/api/v1/lessons/L01/runs/{run_id}/review-queue"
        ).json()
        self.assertEqual(queue_state["review_queue"], [incorrect.id])

        blocked = self.client.post(
            "/api/v1/lessons/L01/attempts", json={"run_id": run_id}
        )
        self.assertEqual(blocked.status_code, 409)
        self.assertEqual(blocked.json()["detail"]["review_queue"], [incorrect.id])

        wrong_review_payload = {
            "run_id": run_id,
            **self._selection_payload(incorrect, correct=False),
            "phase": "review",
        }
        wrong_review = self.client.post(
            f"/api/v1/lessons/L01/answer", json=wrong_review_payload
        )
        self.assertEqual(wrong_review.status_code, 200, wrong_review.text)
        self.assertFalse(wrong_review.json()["review_complete"])
        duplicate_review = self.client.post(
            "/api/v1/lessons/L01/answer", json=wrong_review_payload
        )
        self.assertEqual(duplicate_review.status_code, 200)
        self.assertEqual(duplicate_review.json(), wrong_review.json())
        self.assertEqual(
            self.client.get(
                f"/api/v1/lessons/L01/runs/{run_id}/review-queue"
            ).json()["review_queue"],
            [incorrect.id],
        )

        right_review = self._review_exercise(incorrect, run_id)
        self.assertEqual(right_review.status_code, 200, right_review.text)
        self.assertTrue(right_review.json()["review_complete"])
        result_response = self.client.post(
            "/api/v1/lessons/L01/attempts", json={"run_id": run_id}
        )
        self.assertEqual(result_response.status_code, 200, result_response.text)
        result = result_response.json()
        # The corrected exercise counts as mastered, but the recorded first
        # attempt stays wrong.
        self.assertEqual(result["correct_answers"], len(exercises))
        self.assertEqual(result["mistakes_corrected"], 1)
        self.assertEqual(result["mastered_exercises"], len(exercises))
        self.assertFalse(result["results"][incorrect.sequence - 1]["correct"])
        self.assertTrue(result["results"][incorrect.sequence - 1]["review_corrected"])
        self.assertEqual(
            result["results"][incorrect.sequence - 1]["review_attempts"], 2
        )

    def test_checkpoint_requires_eighty_percent_and_retry_credits_only_improvement(self):
        checkpoint = next(lesson for lesson in LESSONS if lesson["is_checkpoint"])
        checkpoint_id = checkpoint["id"]
        threshold = float(checkpoint["pass_threshold"])
        self._complete_prerequisites(
            [
                lesson["id"]
                for lesson in LESSONS
                if lesson["number"] < checkpoint["number"]
            ]
        )
        checkpoint_exercises = self._exercises(checkpoint_id)
        total = len(checkpoint_exercises)
        # A checkpoint fails when the learner leaves matching mistakes
        # uncorrected. Matching exercises are corrected while the lesson
        # runs, so they are the only mistakes that survive the review.
        match_exercises = [
            exercise
            for exercise in checkpoint_exercises
            if exercise.exercise_type == "matchWords"
        ]
        self.assertTrue(match_exercises)
        failing = set(exercise.id for exercise in match_exercises)
        fail_correct = total - len(failing)
        self.assertLess(fail_correct / total, threshold)
        fail_earned = sum(
            exercise["xp"]
            for exercise in checkpoint["exercises"]
            if exercise["id"] not in failing
        )

        first, _, _ = self._complete_run(
            checkpoint_id,
            correct_predicate=lambda exercise, index: exercise.id not in failing,
        )
        self.assertFalse(first["passed"])
        self.assertEqual(first["correct_answers"], fail_correct)
        self.assertEqual(first["passing_threshold"], round(threshold * 100))
        self.assertFalse(first["completed"])
        self.assertEqual(first["credited_xp"], fail_earned)
        next_lesson_id = LESSON_IDS[LESSON_IDS.index(checkpoint_id) + 1]
        town = {
            row["id"]: row["availability"]
            for row in self.client.get("/api/v1/courses/en_new/town-map").json()
        }
        self.assertEqual(town[next_lesson_id], "locked")

        passed, _, _ = self._complete_run(checkpoint_id, correct_count=total)
        self.assertTrue(passed["passed"])
        self.assertTrue(passed["completed"])
        earned_max = sum(exercise["xp"] for exercise in checkpoint["exercises"])
        self.assertEqual(passed["earned_xp"], earned_max)
        self.assertEqual(passed["credited_xp"], earned_max - fail_earned)
        town = {
            row["id"]: row["availability"]
            for row in self.client.get("/api/v1/courses/en_new/town-map").json()
        }
        self.assertEqual(town[next_lesson_id], "available")

        replay, _, _ = self._complete_run(checkpoint_id)
        self.assertEqual(
            replay["credited_xp"], floor(earned_max * REPLAY_MULTIPLIER)
        )
        self.assertEqual(replay["stat_gains"], {})
        with self.Session() as db:
            self.assertEqual(
                db.query(LessonCompletion)
                .filter_by(user_id=self.user.id, lesson_id=checkpoint_id)
                .count(),
                1,
            )


if __name__ == "__main__":
    unittest.main()
