"""Integration tests for strict battle health (PostgreSQL).

Run with GLOSSA_TEST_POSTGRES_URL set to a disposable glossa_migration_verify_* database
at the current Alembic head with seeded curriculum.
"""
from __future__ import annotations

import os
import threading
import unittest
import uuid
from concurrent.futures import ThreadPoolExecutor

TEST_URL = os.getenv("GLOSSA_TEST_POSTGRES_URL", "")
if TEST_URL:
    if not TEST_URL.rsplit("/", 1)[-1].startswith("glossa_migration_verify"):
        raise RuntimeError("Battle health integration tests require glossa_migration_verify")
    os.environ["DATABASE_URL"] = TEST_URL
    os.environ["JWT_SECRET"] = "battle-health-integration-test-secret"
    os.environ["GLOSSA_CONTENT_ENVIRONMENT"] = "development"

from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select
from sqlalchemy.engine import make_url
from sqlalchemy.orm import sessionmaker

from app import database as database_module
from app import main as main_module
from app.config import settings
from app.main import app
from app.models import Attempt, Exercise, ExerciseSubmission, Lesson, LessonCompletion, LessonProgress, LessonRun, LessonRunBattleEvent, User
from app.security import create_token

if TEST_URL and database_module.engine.url != make_url(TEST_URL):
    settings.database_url = TEST_URL
    settings.jwt_secret = "battle-health-integration-test-secret"
    settings.content_environment = "development"
    database_module.engine = create_engine(TEST_URL, pool_pre_ping=True)
    _session_factory = sessionmaker(bind=database_module.engine, autoflush=False, expire_on_commit=False)
    database_module.SessionLocal = _session_factory
    main_module.SessionLocal = _session_factory

SessionLocal = database_module.SessionLocal


@unittest.skipUnless(TEST_URL, "Set GLOSSA_TEST_POSTGRES_URL for battle health integration tests")
class TestBattleHealthIntegration(unittest.TestCase):
    lesson_id = "L01"

    def setUp(self):
        self.db = SessionLocal()
        self.lesson = self.db.get(Lesson, self.lesson_id)
        self.assertIsNotNone(self.lesson)
        suffix = uuid.uuid4().hex
        self.user = User(
            name=f"Battle {suffix[:8]}",
            email=f"battle-{suffix}@example.com",
            password_hash="unused-test-fixture",
            active_course_id="en_new",
        )
        self.db.add(self.user)
        self.db.commit()
        self.db.refresh(self.user)
        self.token = create_token(self.user.id)
        self.exercises = list(
            self.db.scalars(
                select(Exercise).where(Exercise.lesson_id == self.lesson_id).order_by(Exercise.sequence)
            ).all()
        )
        self.assertTrue(self.exercises)

    def tearDown(self):
        try:
            user_ids = list(self.db.scalars(select(User.id).where(User.email.like("battle-%@example.com"))).all())
            if user_ids:
                run_ids = list(self.db.scalars(select(LessonRun.run_id).where(LessonRun.user_id.in_(user_ids))).all())
                if run_ids:
                    self.db.query(LessonRunBattleEvent).filter(LessonRunBattleEvent.run_id.in_(run_ids)).delete(synchronize_session=False)
                for model in (ExerciseSubmission, LessonProgress, LessonCompletion, Attempt, LessonRun):
                    self.db.query(model).filter(model.user_id.in_(user_ids)).delete(synchronize_session=False)
                self.db.query(User).filter(User.id.in_(user_ids)).delete(synchronize_session=False)
            self.db.commit()
        finally:
            self.db.close()

    def _start(self):
        with TestClient(app) as client:
            r = client.post(f"/api/v1/lessons/{self.lesson_id}/start", headers={"Authorization": f"Bearer {self.token}"})
        self.assertEqual(r.status_code, 200, r.text)
        return r.json()

    def _answer(self, run_id, exercise, *, correct=True, submission_id=None):
        sid = submission_id or uuid.uuid4().hex
        payload = {"run_id": run_id, "exercise_id": exercise.id, "submission_id": sid}
        if exercise.exercise_type == "matchWords":
            pairs = exercise.correct_answer_config["pairs"]
            if correct:
                # send one correct pair
                left = next(iter(pairs))
                payload["selected_pairs"] = {left: pairs[left]}
            else:
                left = next(iter(pairs))
                wrong_right = next(v for v in pairs.values() if v != pairs[left])
                payload["selected_pairs"] = {left: wrong_right}
        elif exercise.exercise_type == "translate":
            seq = list(exercise.correct_answer_config["correct_sequence"])
            if correct:
                payload["selected_tile_ids"] = seq
            else:
                wrong = list(reversed(seq))
                if wrong == seq:
                    if len(seq) > 1:
                        wrong = seq[1:] + seq[:1]
                    else:
                        # single-tile: use any other option id as a wrong tile selection
                        pool = [o["id"] for o in (exercise.options or []) if isinstance(o, dict) and o.get("id") and o.get("id") != seq[0]]
                        wrong = [pool[0]] if pool else [seq[0] + "_wrong"]
                payload["selected_tile_ids"] = wrong
        elif exercise.exercise_type == "dialogueComplete":
            correct_answers = dict(exercise.correct_answer_config["dialogue_answers"])
            if correct:
                payload["selected_dialogue_answers"] = correct_answers
            else:
                slot = next(iter(correct_answers.keys()))
                options = []
                for group in exercise.options or []:
                    if isinstance(group, dict) and (str(group.get("slot_index")) == str(slot) or group.get("slot") == slot):
                        options = group.get("options") or []
                        break
                if not options:
                    options = [o for o in (exercise.options or []) if isinstance(o, dict) and "id" in o]
                wrong_opt = next((o["id"] for o in options if o.get("id") != correct_answers[slot]), None)
                if wrong_opt is None:
                    raise AssertionError(f"No wrong dialogue option found for {exercise.id}")
                payload["selected_dialogue_answers"] = {slot: wrong_opt}
        else:
            if correct:
                payload["selected_option_id"] = exercise.answer_id
            else:
                payload["selected_option_id"] = next(o["id"] for o in exercise.options if o["id"] != exercise.answer_id)
        with TestClient(app) as client:
            return client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json=payload)

    def _complete_answers(self, run_id):
        for ex in self.exercises:
            if ex.exercise_type == "matchWords":
                for left, right in ex.correct_answer_config["pairs"].items():
                    r = self._answer(run_id, ex, correct=True, submission_id=uuid.uuid4().hex)
                    # for match we need to send pair payload directly
                    with TestClient(app) as client:
                        r = client.post(
                            f"/api/v1/lessons/{self.lesson_id}/answer",
                            headers={"Authorization": f"Bearer {self.token}"},
                            json={"run_id": run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "selected_pairs": {left: right}},
                        )
                    self.assertEqual(r.status_code, 200, r.text)
            elif ex.exercise_type == "translate":
                r = self._answer(run_id, ex, correct=True)
                self.assertEqual(r.status_code, 200, r.text)
            elif ex.exercise_type == "dialogueComplete":
                r = self._answer(run_id, ex, correct=True)
                self.assertEqual(r.status_code, 200, r.text)
            else:
                r = self._answer(run_id, ex, correct=True)
                self.assertEqual(r.status_code, 200, r.text)

    def _finalize(self, run_id):
        with TestClient(app) as client:
            return client.post(f"/api/v1/lessons/{self.lesson_id}/attempts", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": run_id})

    def _non_match_exercise(self):
        return next(ex for ex in self.exercises if ex.exercise_type not in ("matchWords","translate","dialogueComplete"))

    def _option_exercises(self, n):
        # exclude matchWords (pair-based) and translate (tile sequence can be tricky for wrong answers)
        exs = [ex for ex in self.exercises if ex.exercise_type not in ("matchWords", "translate")]
        self.assertGreaterEqual(len(exs), n)
        return exs[:n]

    def _match_exercise(self):
        return next(ex for ex in self.exercises if ex.exercise_type == "matchWords")

    def test_new_run_initializes_three_lives_and_full_enemy_hp(self):
        state = self._start()
        self.assertEqual(state["battle"]["max_lives"], 3)
        self.assertEqual(state["battle"]["lives_remaining"], 3)
        self.assertFalse(state["battle"]["is_defeated"])
        self.assertGreater(state["battle"]["enemy_hp_max"], 0)
        self.assertEqual(state["battle"]["enemy_hp_remaining"], state["battle"]["enemy_hp_max"])
        run = self.db.get(LessonRun, state["run_id"])
        self.assertIsNotNone(run)
        self.assertTrue(run.strict_health)

    def test_correct_answer_reduces_enemy_hp_wrong_deducts_one_life(self):
        state = self._start()
        run_id = state["run_id"]
        ex = self._non_match_exercise()
        ok = self._answer(run_id, ex, correct=True)
        self.assertEqual(ok.status_code, 200, ok.text)
        body = ok.json()
        self.assertTrue(body["correct"])
        self.assertLess(body["battle"]["enemy_hp_remaining"], body["battle"]["enemy_hp_max"])
        self.assertEqual(body["battle"]["lives_remaining"], 3)
        # wrong answer on a different exercise
        ex2 = next(e for e in self.exercises if e.id != ex.id and e.exercise_type not in ("matchWords","translate"))
        bad = self._answer(run_id, ex2, correct=False)
        self.assertEqual(bad.status_code, 200, bad.text)
        b = bad.json()
        self.assertFalse(b["correct"])
        self.assertEqual(b["battle"]["lives_remaining"], 2)

    def test_matching_pair_damage_and_wrong_pair_life_loss(self):
        state = self._start()
        run_id = state["run_id"]
        ex = self._match_exercise()
        pairs = ex.correct_answer_config["pairs"]
        lefts = list(pairs.keys())
        # correct pair
        with TestClient(app) as client:
            r = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "selected_pairs": {lefts[0]: pairs[lefts[0]]}})
        self.assertEqual(r.status_code, 200, r.text)
        body = r.json()
        self.assertTrue(body.get("pair_correct", body.get("correct")))
        hp_after_correct = body["battle"]["enemy_hp_remaining"]
        self.assertLess(hp_after_correct, body["battle"]["enemy_hp_max"])
        # wrong pair on a fresh run (avoids reusing an already-matched right)
        state2 = self._start()
        run2 = state2["run_id"]
        wrong_right = next(v for v in pairs.values() if v != pairs[lefts[0]])
        with TestClient(app) as client:
            r2 = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": run2, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "selected_pairs": {lefts[0]: wrong_right}})
        self.assertEqual(r2.status_code, 200, r2.text)
        b2 = r2.json()
        self.assertFalse(b2.get("pair_correct", True))
        self.assertEqual(b2["battle"]["lives_remaining"], 2)

    def test_duplicate_submission_does_not_duplicate_damage_or_life_loss(self):
        state = self._start()
        run_id = state["run_id"]
        ex = self._non_match_exercise()
        sid = "dup-" + uuid.uuid4().hex
        r1 = self._answer(run_id, ex, correct=True, submission_id=sid)
        r2 = self._answer(run_id, ex, correct=True, submission_id=sid)
        self.assertEqual(r1.status_code, 200, r1.text)
        self.assertEqual(r2.status_code, 200, r2.text)
        self.assertEqual(r1.json()["battle"]["enemy_hp_remaining"], r2.json()["battle"]["enemy_hp_remaining"])
        self.assertEqual(r1.json()["battle"]["lives_remaining"], r2.json()["battle"]["lives_remaining"])
        # duplicate wrong
        ex2 = next(e for e in self.exercises if e.id != ex.id and e.exercise_type not in ("matchWords","translate"))
        sid2 = "dupw-" + uuid.uuid4().hex
        w1 = self._answer(run_id, ex2, correct=False, submission_id=sid2)
        w2 = self._answer(run_id, ex2, correct=False, submission_id=sid2)
        self.assertEqual(w1.json()["battle"]["lives_remaining"], w2.json()["battle"]["lives_remaining"])

    def test_invalid_submission_does_not_deduct_life(self):
        state = self._start()
        run_id = state["run_id"]
        ex = self._non_match_exercise()
        # missing selected_option_id for non-match
        with TestClient(app) as client:
            r = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex})
        self.assertIn(r.status_code, (400, 422), r.text)
        self.db.expire_all()
        run = self.db.get(LessonRun, run_id)
        self.assertEqual(run.lives_remaining, 3)

    def test_third_life_loss_is_terminal_and_persists(self):
        state = self._start()
        run_id = state["run_id"]
        # answer 3 different non-match questions incorrectly
        non_match = self._option_exercises(3)
        last = None
        for ex in non_match:
            last = self._answer(run_id, ex, correct=False, submission_id=uuid.uuid4().hex)
            self.assertEqual(last.status_code, 200, last.text)
        self.assertTrue(last.json()["battle"]["is_defeated"])
        self.assertEqual(last.json()["battle"]["lives_remaining"], 0)
        # persists in DB
        self.db.expire_all()
        run = self.db.get(LessonRun, run_id)
        self.assertTrue(run.is_defeated)
        self.assertIsNotNone(run.defeated_at)
        self.assertEqual(run.lives_remaining, 0)

    def test_defeated_run_rejects_new_answers_and_completion(self):
        state = self._start()
        run_id = state["run_id"]
        non_match = self._option_exercises(3)
        for ex in non_match:
            self._answer(run_id, ex, correct=False, submission_id=uuid.uuid4().hex)
        # new answer rejected
        extra = next(e for e in self.exercises if e.id not in {x.id for x in non_match})
        r = self._answer(run_id, extra, correct=True, submission_id=uuid.uuid4().hex)
        self.assertEqual(r.status_code, 409, r.text)
        # completion rejected
        fin = self._finalize(run_id)
        self.assertEqual(fin.status_code, 409, fin.text)

    def test_defeated_run_awards_no_xp_and_keeps_prior_progress(self):
        # give user prior progress
        self.user.xp = 55
        self.user.lessons_completed = 2
        self.db.commit()
        state = self._start()
        run_id = state["run_id"]
        non_match = self._option_exercises(3)
        for ex in non_match:
            self._answer(run_id, ex, correct=False, submission_id=uuid.uuid4().hex)
        fin = self._finalize(run_id)
        self.assertEqual(fin.status_code, 409)
        self.db.expire_all()
        user = self.db.get(User, self.user.id)
        self.assertEqual(user.xp, 55)
        self.assertEqual(user.lessons_completed, 2)
        self.assertEqual(self.db.query(LessonCompletion).filter_by(user_id=self.user.id, lesson_id=self.lesson_id).count(), 0)

    def test_retry_creates_fresh_run_and_history_remains(self):
        state = self._start()
        old_run = state["run_id"]
        non_match = self._option_exercises(3)
        for ex in non_match:
            self._answer(old_run, ex, correct=False, submission_id=uuid.uuid4().hex)
        # retry = new start
        state2 = self._start()
        self.assertNotEqual(state2["run_id"], old_run)
        self.assertEqual(state2["battle"]["lives_remaining"], 3)
        self.assertFalse(state2["battle"]["is_defeated"])
        self.assertEqual(state2["battle"]["enemy_hp_remaining"], state2["battle"]["enemy_hp_max"])
        # old run still stored
        self.db.expire_all()
        old = self.db.get(LessonRun, old_run)
        self.assertIsNotNone(old)
        self.assertTrue(old.is_defeated)

    def test_successful_completion_exhausts_enemy_hp_naturally(self):
        state = self._start()
        run_id = state["run_id"]
        # complete all exercises correctly
        for ex in self.exercises:
            if ex.exercise_type == "matchWords":
                for left, right in ex.correct_answer_config["pairs"].items():
                    with TestClient(app) as client:
                        r = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "selected_pairs": {left: right}})
                    self.assertEqual(r.status_code, 200, r.text)
            elif ex.exercise_type == "translate":
                r = self._answer(run_id, ex, correct=True)
                self.assertEqual(r.status_code, 200, r.text)
            elif ex.exercise_type == "dialogueComplete":
                r = self._answer(run_id, ex, correct=True)
                self.assertEqual(r.status_code, 200, r.text)
            else:
                r = self._answer(run_id, ex, correct=True)
                self.assertEqual(r.status_code, 200, r.text)
        fin = self._finalize(run_id)
        self.assertEqual(fin.status_code, 200, fin.text)
        body = fin.json()
        self.assertTrue(body["passed"])
        self.db.expire_all()
        run = self.db.get(LessonRun, run_id)
        self.assertEqual(run.lives_remaining, 3)
        self.assertEqual(run.enemy_hp_remaining, 0)
        self.assertFalse(run.is_defeated)

    def test_concurrent_wrong_answers_cannot_bypass_defeat(self):
        state = self._start()
        run_id = state["run_id"]
        # fire wrong answers concurrently (enough to exhaust 3 lives)
        targets = self._option_exercises(3)
        barrier = threading.Barrier(len(targets))

        def wrong_payload(ex):
            if ex.exercise_type == "translate":
                seq = list(ex.correct_answer_config["correct_sequence"])
                wrong = list(reversed(seq))
                if wrong == seq:
                    if len(seq) > 1:
                        wrong = seq[1:] + seq[:1]
                    else:
                        pool = [o["id"] for o in (ex.options or []) if isinstance(o, dict) and o.get("id") and o.get("id") != seq[0]]
                        wrong = [pool[0]] if pool else [seq[0] + "_wrong"]
                return {"selected_tile_ids": wrong}
            if ex.exercise_type == "dialogueComplete":
                correct_answers = dict(ex.correct_answer_config["dialogue_answers"])
                slot = next(iter(correct_answers.keys()))
                # options may be grouped by slot or a flat option list
                options = []
                for group in ex.options or []:
                    if isinstance(group, dict) and (str(group.get("slot_index")) == str(slot) or group.get("slot") == slot):
                        options = group.get("options") or []
                        break
                if not options:
                    # flat option list
                    options = [o for o in (ex.options or []) if isinstance(o, dict) and "id" in o]
                wrong_opt = next((o["id"] for o in options if o.get("id") != correct_answers[slot]), None)
                if wrong_opt is None:
                    raise AssertionError(f"No wrong dialogue option found for {ex.id}")
                return {"selected_dialogue_answers": {slot: wrong_opt}}
            return {"selected_option_id": next(o["id"] for o in ex.options if o["id"] != ex.answer_id)}

        def send(ex):
            payload = wrong_payload(ex)
            with TestClient(app) as client:
                barrier.wait(timeout=10)
                return client.post(
                    f"/api/v1/lessons/{self.lesson_id}/answer",
                    headers={"Authorization": f"Bearer {self.token}"},
                    json={"run_id": run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, **payload},
                )

        with ThreadPoolExecutor(max_workers=len(targets)) as pool:
            responses = list(pool.map(send, targets))
        # All should be 200 (accepted/rejected-as-defeat) or 409 after defeat; none should grant extra lives
        self.assertTrue(all(r.status_code in (200, 409) for r in responses), [(r.status_code, r.text) for r in responses])
        self.db.expire_all()
        run = self.db.get(LessonRun, run_id)
        self.assertTrue(run.is_defeated)
        self.assertEqual(run.lives_remaining, 0)
        # no rewards
        self.assertEqual(self.db.query(LessonCompletion).filter_by(user_id=self.user.id, lesson_id=self.lesson_id).count(), 0)

    def test_wrong_review_deducts_life_and_correct_review_applies_damage_without_restoring_life(self):
        state = self._start()
        run_id = state["run_id"]
        ex = self._non_match_exercise()
        # make an initial wrong answer so the exercise enters review queue
        wrong = self._answer(run_id, ex, correct=False, submission_id=uuid.uuid4().hex)
        self.assertEqual(wrong.status_code, 200, wrong.text)
        self.assertEqual(wrong.json()["battle"]["lives_remaining"], 2)
        hp_after_wrong = wrong.json()["battle"]["enemy_hp_remaining"]

        # wrong review answer deducts one life
        wrong_review = self._answer(run_id, ex, correct=False, submission_id=uuid.uuid4().hex)
        # For strict health, review is submitted via answer endpoint with phase=review; helper sends normal answer.
        # Use direct review call.
        with TestClient(app) as client:
            # build wrong review payload
            payload = {"run_id": run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "phase": "review"}
            if ex.exercise_type in ("matchWords",):
                pass
            elif ex.exercise_type == "translate":
                seq = list(ex.correct_answer_config["correct_sequence"])
                wrong_seq = list(reversed(seq))
                if wrong_seq == seq and len(seq) > 1:
                    wrong_seq = seq[1:] + seq[:1]
                payload["selected_tile_ids"] = wrong_seq
            elif ex.exercise_type == "dialogueComplete":
                correct_answers = dict(ex.correct_answer_config["dialogue_answers"])
                slot = next(iter(correct_answers.keys()))
                options = [o for o in (ex.options or []) if isinstance(o, dict) and "id" in o]
                wrong_opt = next((o["id"] for o in options if o.get("id") != correct_answers[slot]), None)
                payload["selected_dialogue_answers"] = {slot: wrong_opt}
            else:
                payload["selected_option_id"] = next(o["id"] for o in ex.options if o["id"] != ex.answer_id)
            rr = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json=payload)
        self.assertEqual(rr.status_code, 200, rr.text)
        rrj = rr.json()
        self.assertFalse(rrj["correct"])
        self.assertEqual(rrj["battle"]["lives_remaining"], 1)
        self.assertEqual(rrj["battle"]["enemy_hp_remaining"], hp_after_wrong)

        # correct review applies damage but does not restore lives
        with TestClient(app) as client:
            payload = {"run_id": run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "phase": "review"}
            if ex.exercise_type == "translate":
                payload["selected_tile_ids"] = list(ex.correct_answer_config["correct_sequence"])
            elif ex.exercise_type == "dialogueComplete":
                payload["selected_dialogue_answers"] = dict(ex.correct_answer_config["dialogue_answers"])
            else:
                payload["selected_option_id"] = ex.answer_id
            cr = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json=payload)
        self.assertEqual(cr.status_code, 200, cr.text)
        crj = cr.json()
        self.assertTrue(crj["correct"])
        self.assertEqual(crj["battle"]["lives_remaining"], 1)
        self.assertLess(crj["battle"]["enemy_hp_remaining"], hp_after_wrong)

    def test_legacy_lesson_run_remains_compatible(self):
        # Legacy run: strict_health False, no battle HP state.
        legacy_run_id = "legacy-" + uuid.uuid4().hex
        self.db.add(LessonRun(
            run_id=legacy_run_id,
            user_id=self.user.id,
            lesson_id=self.lesson_id,
            strict_health=False,
            max_lives=3,
            lives_remaining=3,
            enemy_hp_max=None,
            enemy_hp_remaining=None,
            is_defeated=False,
            battle_version=0,
        ))
        self.db.commit()
        # answer and finalize through normal API
        for ex in self.exercises:
            if ex.exercise_type == "matchWords":
                for left, right in ex.correct_answer_config["pairs"].items():
                    with TestClient(app) as client:
                        r = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": legacy_run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "selected_pairs": {left: right}})
                    self.assertEqual(r.status_code, 200, r.text)
            elif ex.exercise_type == "translate":
                with TestClient(app) as client:
                    r = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": legacy_run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "selected_tile_ids": list(ex.correct_answer_config["correct_sequence"])})
                self.assertEqual(r.status_code, 200, r.text)
            elif ex.exercise_type == "dialogueComplete":
                with TestClient(app) as client:
                    r = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": legacy_run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "selected_dialogue_answers": dict(ex.correct_answer_config["dialogue_answers"])})
                self.assertEqual(r.status_code, 200, r.text)
            else:
                with TestClient(app) as client:
                    r = client.post(f"/api/v1/lessons/{self.lesson_id}/answer", headers={"Authorization": f"Bearer {self.token}"}, json={"run_id": legacy_run_id, "exercise_id": ex.id, "submission_id": uuid.uuid4().hex, "selected_option_id": ex.answer_id})
                self.assertEqual(r.status_code, 200, r.text)
        fin = self._finalize(legacy_run_id)
        self.assertEqual(fin.status_code, 200, fin.text)
        self.assertTrue(fin.json()["passed"])

    def test_defeated_state_persists_after_app_restart(self):
        state = self._start()
        run_id = state["run_id"]
        for ex in self._option_exercises(3):
            r = self._answer(run_id, ex, correct=False, submission_id=uuid.uuid4().hex)
            self.assertEqual(r.status_code, 200, r.text)
        self.db.expire_all()
        run = self.db.get(LessonRun, run_id)
        self.assertTrue(run.is_defeated)
        self.assertEqual(run.lives_remaining, 0)
        # Simulate app restart by using a fresh TestClient (new app context) and reading via API.
        with TestClient(app) as client:
            # starting a new run should create a fresh run, not revive the defeated one
            started = client.post(f"/api/v1/lessons/{self.lesson_id}/start", headers={"Authorization": f"Bearer {self.token}"})
            self.assertEqual(started.status_code, 200, started.text)
            self.assertNotEqual(started.json()["run_id"], run_id)
            self.assertFalse(started.json()["battle"]["is_defeated"])
        self.db.expire_all()
        old = self.db.get(LessonRun, run_id)
        self.assertTrue(old.is_defeated)
        self.assertEqual(old.lives_remaining, 0)
