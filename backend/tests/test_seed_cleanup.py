"""Startup seeding is idempotent and keeps historical curriculum records."""

import unittest
from unittest.mock import patch

from fastapi.testclient import TestClient
from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

import seed as seed_module
from app.curriculum_blueprint import CURRICULUM_VERSION, load_curriculum
from app.database import Base
from app.main import app, db_session
from app.models import Course, Exercise, Language, Lesson, Unit


class TestStartupSeedPreservesHistory(unittest.TestCase):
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
                    Language(
                        id="ne",
                        name_english="Nepali",
                        name_native="Nepali",
                        script="Devanagari",
                    ),
                ]
            )
            db.flush()
            db.add_all(
                [
                    Course(
                        id="en_new",
                        source_language_id="en",
                        target_language_id="new",
                        name="Historical course title",
                        is_published=True,
                        is_active=True,
                    ),
                    Course(
                        id="en_ne",
                        source_language_id="en",
                        target_language_id="ne",
                        name="Unrelated course",
                        is_published=True,
                        is_active=True,
                    ),
                ]
            )
            db.flush()
            for unit_number in range(1, 3):
                unit = Unit(
                    course_id="en_new",
                    curriculum_version="legacy",
                    sequence=unit_number,
                    title=f"Historical unit {unit_number}",
                )
                db.add(unit)
                db.flush()
                for lesson_number in range(1, 3):
                    lesson_id = f"old_{unit_number}_{lesson_number}"
                    db.add(
                        Lesson(
                            id=lesson_id,
                            unit_id=unit.id,
                            sequence=lesson_number,
                            title=f"Historical lesson {lesson_id}",
                            subtitle="Preserve",
                            exercise_type="fillBlank",
                        )
                    )
                    db.add(
                        Exercise(
                            id=f"{lesson_id}_exercise",
                            lesson_id=lesson_id,
                            exercise_type="fillBlank",
                            instruction="Historical exercise",
                            options=[],
                        )
                    )
            db.commit()

    def tearDown(self):
        self.engine.dispose()

    def test_seed_adds_new_version_without_replacing_historical_content(self):
        with patch.object(seed_module, "SessionLocal", self.Session):
            seed_module.seed()
            seed_module.seed()

        with self.Session() as db:
            self.assertEqual(
                db.scalar(
                    select(Course.name).where(Course.id == "en_new")
                ),
                "English → Newari",
            )
            self.assertEqual(db.get(Course, "en_ne").name, "Unrelated course")
            self.assertTrue(db.get(Course, "en_ne").is_active)

            old_lessons = list(
                db.scalars(select(Lesson).where(Lesson.id.like("old_%")))
            )
            old_exercises = list(
                db.scalars(
                    select(Exercise)
                    .join(Lesson)
                    .where(Lesson.id.like("old_%"))
                )
            )
            self.assertEqual(len(old_lessons), 4)
            self.assertEqual(len(old_exercises), 4)
            self.assertEqual(old_lessons[0].title, "Historical lesson old_1_1")

            new_units = list(
                db.scalars(
                    select(Unit).where(
                        Unit.course_id == "en_new",
                        Unit.curriculum_version == CURRICULUM_VERSION,
                    )
                )
            )
            new_lessons = list(
                db.scalars(
                    select(Lesson)
                    .join(Unit)
                    .where(Unit.curriculum_version == CURRICULUM_VERSION)
                )
            )
            new_exercises = list(
                db.scalars(
                    select(Exercise)
                    .join(Lesson)
                    .join(Unit)
                    .where(Unit.curriculum_version == CURRICULUM_VERSION)
                )
            )
            content = load_curriculum()
            self.assertEqual(len(new_units), len(content["units"]))
            self.assertEqual(len(new_lessons), len(content["lessons"]))
            self.assertEqual(
                len(new_exercises),
                sum(lesson["exercise_count"] for lesson in content["lessons"]),
            )
            self.assertTrue(all(not lesson.is_published for lesson in new_lessons))


class TestFreshLearnerOnboardingDiscovery(unittest.TestCase):
    """A freshly registered learner must discover and enrol in the active course.

    Regression: the seeded course row was left unpublished, so
    GET /api/v1/courses returned nothing for users whose active_course_id
    was still null and onboarding showed "No language courses are available".
    """

    def setUp(self):
        self.engine = create_engine(
            "sqlite://",
            connect_args={"check_same_thread": False},
            poolclass=StaticPool,
        )
        Base.metadata.create_all(self.engine)
        self.Session = sessionmaker(bind=self.engine, expire_on_commit=False)
        with patch.object(seed_module, "SessionLocal", self.Session):
            seed_module.seed()
        app.dependency_overrides[db_session] = self._db_override
        self.client = TestClient(app)

    def tearDown(self):
        self.client.close()
        app.dependency_overrides.pop(db_session, None)
        self.engine.dispose()

    def _db_override(self):
        db = self.Session()
        try:
            yield db
        finally:
            db.close()

    def test_seeded_active_course_is_published_and_active(self):
        with self.Session() as db:
            course = db.get(Course, "en_new")
            self.assertIsNotNone(course)
            self.assertTrue(course.is_published)
            self.assertTrue(course.is_active)

    def test_registered_learner_discovers_and_enrols_in_the_active_course(self):
        register = self.client.post(
            "/api/v1/auth/register",
            json={
                "name": "Fresh Learner",
                "email": "fresh@example.com",
                "password": "FreshPass123!",
            },
        )
        self.assertEqual(register.status_code, 201, register.text)
        body = register.json()
        # Onboarding defers course assignment until the language screen.
        self.assertIsNone(body["user"]["active_course_id"])
        headers = {"Authorization": f"Bearer {body['access_token']}"}

        courses = self.client.get("/api/v1/courses", headers=headers)
        self.assertEqual(courses.status_code, 200, courses.text)
        rows = courses.json()
        self.assertIn(
            "en_new",
            [row["id"] for row in rows],
            "the active curriculum course must be discoverable during onboarding",
        )
        newari = next(row for row in rows if row["id"] == "en_new")
        self.assertTrue(newari["is_published"])
        self.assertEqual(newari["target_language"]["name_native"], "नेपाल भाषा")
        self.assertEqual(newari["target_language"]["name_english"], "Newari")

        enroll = self.client.put(
            "/api/v1/users/me/active-course",
            headers=headers,
            json={"active_course_id": "en_new"},
        )
        self.assertEqual(enroll.status_code, 200, enroll.text)
        self.assertEqual(enroll.json()["active_course_id"], "en_new")


if __name__ == "__main__":
    unittest.main()
