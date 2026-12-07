"""Focused migration compatibility checks for 0013_strict_battle_health.

Requires GLOSSA_TEST_POSTGRES_URL pointing to a disposable glossa_migration_verify_* database.
Runs inside a transaction and rolls back so the shared test DB schema is not polluted.
"""
from __future__ import annotations

import os
import unittest

from sqlalchemy import create_engine, text

TEST_URL = os.getenv("GLOSSA_TEST_POSTGRES_URL", "")


@unittest.skipUnless(TEST_URL, "Set GLOSSA_TEST_POSTGRES_URL to a disposable glossa_migration_verify_* database")
class Migration0013CompatibilityTests(unittest.TestCase):
    def test_rejects_incompatible_existing_event_table(self):
        if not TEST_URL.rsplit("/", 1)[-1].startswith("glossa_migration_verify"):
            self.skipTest("Disposable glossa_migration_verify_* database required")
        engine = create_engine(TEST_URL, pool_pre_ping=True)
        conn = engine.connect()
        trans = conn.begin()
        try:
            conn.execute(text("DROP TABLE IF EXISTS lesson_run_battle_events CASCADE"))
            conn.execute(text("DROP TABLE IF EXISTS lesson_runs CASCADE"))
            conn.execute(text("CREATE TABLE lesson_runs (run_id VARCHAR(64) PRIMARY KEY, user_id INTEGER NOT NULL, lesson_id VARCHAR NOT NULL)"))
            conn.execute(text("""
                CREATE TABLE lesson_run_battle_events (
                    id INTEGER PRIMARY KEY,
                    run_id VARCHAR(64) NOT NULL,
                    event_key VARCHAR(160) NOT NULL,
                    event_type VARCHAR(40) NOT NULL,
                    life_delta INTEGER NULL,
                    hp_delta INTEGER NOT NULL DEFAULT 0,
                    response_payload JSON NULL,
                    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
                )
            """))
            from alembic.operations import Operations
            from alembic.migration import MigrationContext
            import importlib.util, pathlib

            path = pathlib.Path(__file__).resolve().parents[1] / "migrations" / "versions" / "0013_strict_battle_health.py"
            spec = importlib.util.spec_from_file_location("mig0013", path)
            mod = importlib.util.module_from_spec(spec)
            assert spec.loader is not None
            spec.loader.exec_module(mod)

            ctx = MigrationContext.configure(conn)
            original_op = mod.op
            mod.op = Operations(ctx)
            try:
                with self.assertRaises(RuntimeError) as ctx_err:
                    mod.upgrade()
                self.assertIn("life_delta", str(ctx_err.exception).lower())
            finally:
                mod.op = original_op
        finally:
            trans.rollback()
            conn.close()
            engine.dispose()
