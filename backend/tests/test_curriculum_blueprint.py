"""Tests for the authoritative JSON curriculum and its idempotent seeder."""

from copy import deepcopy
import unittest

from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker

from app.curriculum_blueprint import (
    CURRICULUM_VERSION,
    load_curriculum,
    seed_curriculum,
    validate_curriculum,
)
from app.database import Base
from app.models import Course, Exercise, Language, Lesson, Unit


class TestNewariCurriculum(unittest.TestCase):
    def setUp(self):
        self.engine = create_engine("sqlite:///:memory:")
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
                ]
            )
            db.add(
                Course(
                    id="en_new",
                    source_language_id="en",
                    target_language_id="new",
                    name="English to Newari",
                    is_published=True,
                    is_active=True,
                )
            )
            db.commit()

    def tearDown(self):
        self.engine.dispose()

    def test_source_has_expected_dynamic_totals_and_playable_formats(self):
        content = load_curriculum()
        validate_curriculum(content)
        lessons = content["lessons"]
        total_exercises = sum(len(lesson["exercises"]) for lesson in lessons)
        total_xp = sum(lesson["xp_max"] for lesson in lessons)

        # Structural invariants: full vocabulary coverage, one checkpoint per
        # unit, and internal totals that match the declared progression.
        self.assertEqual(len(content["units"]), 5)
        self.assertEqual(len(content["words"]), 70)
        self.assertGreater(len(lessons), 0)
        self.assertEqual(
            total_exercises, content["progression"]["totals"]["exercises"]
        )
        self.assertEqual(total_xp, content["progression"]["totals"]["xp_max"])
        self.assertEqual(
            {
                exercise["type"]
                for lesson in lessons
                for exercise in lesson["exercises"]
            },
            {"matchWords", "fillBlank", "translate", "dialogueComplete"},
        )
        self.assertEqual(
            sum(lesson["is_checkpoint"] for lesson in lessons),
            len(content["units"]),
        )
        self.assertTrue(all(not lesson["is_published"] for lesson in lessons))
        # Units must list every lesson in play order.
        listed_ids = [
            lesson_id for unit in content["units"] for lesson_id in unit["lesson_ids"]
        ]
        self.assertEqual(sorted(listed_ids), sorted(lesson["id"] for lesson in lessons))

    def test_source_rejects_dangling_words_and_malformed_playable_layouts(self):
        source = load_curriculum()

        def locate(exercise_type: str) -> tuple[int, int]:
            for lesson_index, lesson in enumerate(source["lessons"]):
                for exercise_index, exercise in enumerate(lesson["exercises"]):
                    if exercise["type"] == exercise_type:
                        return lesson_index, exercise_index
            raise AssertionError(f"curriculum contains no {exercise_type} exercise")

        pair_lesson, pair_exercise = locate("matchWords")
        invalid_pair = deepcopy(source)
        invalid_pair["lessons"][pair_lesson]["exercises"][pair_exercise]["pairs"][0][
            "word_id"
        ] = "missing-word"
        with self.assertRaisesRegex(ValueError, "unknown pair word"):
            validate_curriculum(invalid_pair)

        blank_lesson, blank_exercise = locate("fillBlank")
        missing_blank = deepcopy(source)
        missing_blank["lessons"][blank_lesson]["exercises"][blank_exercise]["layout"][
            "sentence"
        ] = [{"text": "No answer slot"}]
        with self.assertRaisesRegex(ValueError, "exactly one blank"):
            validate_curriculum(missing_blank)

        translate_lesson, translate_exercise = locate("translate")
        unknown_tile = deepcopy(source)
        unknown_tile["lessons"][translate_lesson]["exercises"][translate_exercise][
            "correct_sequence"
        ] = ["missing-tile"]
        with self.assertRaisesRegex(ValueError, "unknown translation tile"):
            validate_curriculum(unknown_tile)

        dialogue_lesson, dialogue_exercise = locate("dialogueComplete")
        wrong_blank_count = deepcopy(source)
        wrong_blank_count["lessons"][dialogue_lesson]["exercises"][
            dialogue_exercise
        ]["blank_count"] = 2
        with self.assertRaisesRegex(ValueError, "invalid blank count"):
            validate_curriculum(wrong_blank_count)

    def test_seed_is_idempotent_and_preserves_legacy_rows(self):
        with self.Session() as db:
            legacy_unit = Unit(
                course_id="en_new",
                curriculum_version="legacy",
                sequence=1,
                title="Historical unit",
            )
            db.add(legacy_unit)
            db.flush()
            legacy_lesson = Lesson(
                id="historical_lesson",
                unit_id=legacy_unit.id,
                sequence=1,
                title="Historical lesson",
                subtitle="Do not replace",
                exercise_type="fillBlank",
            )
            db.add(legacy_lesson)
            db.commit()

            content = load_curriculum()
            total_exercises = sum(
                len(lesson["exercises"]) for lesson in content["lessons"]
            )
            first = seed_curriculum(db)
            db.commit()
            second = seed_curriculum(db)
            db.commit()

            self.assertEqual(first["unit_count"], len(content["units"]))
            self.assertEqual(first["lesson_count"], len(content["lessons"]))
            self.assertEqual(first["exercise_count"], total_exercises)
            self.assertEqual(first["word_count"], len(content["words"]))
            self.assertEqual(first["xp_max"], sum(
                lesson["xp_max"] for lesson in content["lessons"]
            ))
            self.assertEqual(first["lessons_created"], len(content["lessons"]))
            self.assertEqual(first["exercises_created"], total_exercises)
            self.assertEqual(second["lessons_created"], 0)
            self.assertEqual(second["exercises_created"], 0)
            self.assertEqual(
                db.scalar(
                    select(Lesson.title).where(Lesson.id == "historical_lesson")
                ),
                "Historical lesson",
            )
            active_units = list(
                db.scalars(
                    select(Unit).where(
                        Unit.course_id == "en_new",
                        Unit.curriculum_version == CURRICULUM_VERSION,
                    )
                )
            )
            active_lessons = list(
                db.scalars(
                    select(Lesson)
                    .join(Unit)
                    .where(Unit.curriculum_version == CURRICULUM_VERSION)
                )
            )
            active_exercises = list(
                db.scalars(
                    select(Exercise)
                    .join(Lesson)
                    .join(Unit)
                    .where(Unit.curriculum_version == CURRICULUM_VERSION)
                )
            )
            self.assertEqual(len(active_units), len(content["units"]))
            self.assertEqual(len(active_lessons), len(content["lessons"]))
            self.assertEqual(len(active_exercises), total_exercises)
            self.assertTrue(all(not lesson.is_published for lesson in active_lessons))
            self.assertTrue(
                all(exercise.audio_key is None for exercise in active_exercises)
            )
            # Within every unit the lesson sequences are unique and ordered
            # 1..n so the town map and prerequisite chain keep their order.
            lessons_by_unit: dict[int, list[Lesson]] = {}
            for lesson in active_lessons:
                lessons_by_unit.setdefault(lesson.unit_id, []).append(lesson)
            for unit in active_units:
                sequences = sorted(
                    lesson.sequence for lesson in lessons_by_unit[unit.id]
                )
                self.assertEqual(sequences, list(range(1, len(sequences) + 1)))

    def test_seed_refuses_to_overwrite_a_historical_id_collision(self):
        with self.Session() as db:
            legacy_unit = Unit(
                course_id="en_new",
                curriculum_version="legacy",
                sequence=1,
                title="Historical unit",
            )
            db.add(legacy_unit)
            db.flush()
            db.add(
                Lesson(
                    id="L01",
                    unit_id=legacy_unit.id,
                    sequence=1,
                    title="Historical L01",
                    subtitle="Preserve me",
                    exercise_type="fillBlank",
                )
            )
            db.commit()

            with self.assertRaisesRegex(ValueError, "historical content"):
                seed_curriculum(db)
            db.rollback()
            self.assertEqual(db.get(Lesson, "L01").title, "Historical L01")
            self.assertEqual(
                db.scalar(
                    select(Unit.id).where(
                        Unit.curriculum_version == CURRICULUM_VERSION
                    )
                ),
                None,
            )


if __name__ == "__main__":
    unittest.main()
