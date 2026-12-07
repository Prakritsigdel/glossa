"""Add strict battle health state for lesson runs."""

import logging

import sqlalchemy as sa
from alembic import op

revision = "0013_strict_battle_health"
down_revision = "0012_unique_usernames"
branch_labels = None
depends_on = None

logger = logging.getLogger("alembic.runtime.migration")


def _table_exists(bind, table_name: str) -> bool:
    return table_name in sa.inspect(bind).get_table_names()


def _column_exists(bind, table_name: str, column_name: str) -> bool:
    inspector = sa.inspect(bind)
    if table_name not in inspector.get_table_names():
        return False
    return column_name in {col["name"] for col in inspector.get_columns(table_name)}


def _index_exists(bind, table_name: str, index_name: str) -> bool:
    inspector = sa.inspect(bind)
    if table_name not in inspector.get_table_names():
        return False
    return index_name in {idx["name"] for idx in inspector.get_indexes(table_name)}


def _unique_constraint_exists(bind, table_name: str, constraint_name: str) -> bool:
    inspector = sa.inspect(bind)
    if table_name not in inspector.get_table_names():
        return False
    uniques = {c.get("name") for c in inspector.get_unique_constraints(table_name)}
    # Some backends reflect unique constraints as unique indexes.
    indexes = {i.get("name") for i in inspector.get_indexes(table_name) if i.get("unique")}
    return constraint_name in uniques or constraint_name in indexes


def _norm_type(type_):
    return type_.__class__.__name__.lower()


def _is_compatible_type(actual, expected):
    actual_name = _norm_type(actual)
    expected_name = _norm_type(expected)
    if expected_name in {"integer", "biginteger", "smallinteger"}:
        return actual_name in {"integer", "biginteger", "smallinteger"}
    if expected_name == "boolean":
        return actual_name == "boolean"
    if expected_name in {"datetime"}:
        return actual_name in {"datetime", "timestamp"}
    if expected_name in {"json"}:
        return actual_name in {"json", "jsonb"}
    if expected_name in {"string", "varchar", "text"}:
        return actual_name in {"string", "varchar", "text", "unicode"}
    return actual_name == expected_name


def _norm_default(value):
    if value is None:
        return None
    text = str(value).strip().lower()
    # Postgres may render boolean/integer defaults as 'false'::boolean / '3'::integer.
    for suffix in ("::boolean", "::integer", "::bigint", "::smallint", "::json", "::jsonb"):
        if text.endswith(suffix):
            text = text[: -len(suffix)]
    if text.startswith("(") and text.endswith(")"):
        text = text[1:-1].strip()
    if text.startswith("'") and text.endswith("'"):
        text = text[1:-1]
    return text


def _require_column_compatible(bind, table_name: str, column_name: str, *, nullable, col_type, server_default=None):
    inspector = sa.inspect(bind)
    cols = {col["name"]: col for col in inspector.get_columns(table_name)}
    if column_name not in cols:
        raise RuntimeError(f"Expected column {table_name}.{column_name} to exist")
    col = cols[column_name]
    if bool(col.get("nullable", True)) != bool(nullable):
        raise RuntimeError(
            f"Incompatible nullability for {table_name}.{column_name}: "
            f"expected nullable={nullable}, found nullable={col.get('nullable')}"
        )
    if not _is_compatible_type(col["type"], col_type):
        raise RuntimeError(
            f"Incompatible type for {table_name}.{column_name}: "
            f"expected {_norm_type(col_type)}, found {_norm_type(col['type'])}"
        )
    if server_default is not None:
        expected_default = _norm_default(getattr(server_default, "text", server_default))
        actual_default = _norm_default(col.get("default"))
        # Accept missing server default (e.g. column created by Base.metadata.create_all
        # from model Python defaults) but reject an explicit wrong default.
        if actual_default is not None and actual_default != expected_default:
            raise RuntimeError(
                f"Incompatible default for {table_name}.{column_name}: "
                f"expected {expected_default}, found {actual_default}"
            )


def _require_fk(bind, table_name: str, constrained_columns, referred_table: str, referred_columns, *, ondelete=None):
    inspector = sa.inspect(bind)
    for fk in inspector.get_foreign_keys(table_name):
        if (
            list(fk.get("constrained_columns") or []) == list(constrained_columns)
            and fk.get("referred_table") == referred_table
            and list(fk.get("referred_columns") or []) == list(referred_columns)
        ):
            if ondelete is not None:
                actual = (fk.get("options") or {}).get("ondelete")
                if str(actual).upper() != str(ondelete).upper():
                    raise RuntimeError(
                        f"Incompatible FK on {table_name}({','.join(constrained_columns)}): "
                        f"expected ondelete={ondelete}, found {actual}"
                    )
            return
    raise RuntimeError(
        f"Missing foreign key on {table_name}({','.join(constrained_columns)}) -> {referred_table}({','.join(referred_columns)})"
    )


def _require_unique(bind, table_name: str, name: str, columns):
    inspector = sa.inspect(bind)
    for uc in inspector.get_unique_constraints(table_name):
        if uc.get("name") == name:
            if list(uc.get("column_names") or []) != list(columns):
                raise RuntimeError(f"Incompatible unique constraint {name} on {table_name}")
            return
    for idx in inspector.get_indexes(table_name):
        if idx.get("name") == name and idx.get("unique"):
            if list(idx.get("column_names") or []) != list(columns):
                raise RuntimeError(f"Incompatible unique index {name} on {table_name}")
            return
    raise RuntimeError(f"Missing unique constraint/index {name} on {table_name}")


def _require_index(bind, table_name: str, name: str, columns):
    inspector = sa.inspect(bind)
    for idx in inspector.get_indexes(table_name):
        if idx.get("name") == name:
            if list(idx.get("column_names") or []) != list(columns):
                raise RuntimeError(f"Incompatible index {name} on {table_name}")
            return
    raise RuntimeError(f"Missing index {name} on {table_name}")


def upgrade():
    bind = op.get_bind()

    lesson_run_columns = [
        ("strict_health", sa.Boolean(), False, sa.text("false")),
        ("max_lives", sa.Integer(), False, sa.text("3")),
        ("lives_remaining", sa.Integer(), False, sa.text("3")),
        ("enemy_hp_max", sa.Integer(), True, None),
        ("enemy_hp_remaining", sa.Integer(), True, None),
        ("is_defeated", sa.Boolean(), False, sa.text("false")),
        ("defeated_at", sa.DateTime(timezone=True), True, None),
        ("battle_version", sa.Integer(), False, sa.text("0")),
        ("damage_units_by_exercise", sa.JSON(), True, None),
    ]

    if not _table_exists(bind, "lesson_runs"):
        raise RuntimeError("Expected lesson_runs table to exist before 0013_strict_battle_health")

    for name, col_type, nullable, server_default in lesson_run_columns:
        if not _column_exists(bind, "lesson_runs", name):
            logger.info("Adding column lesson_runs.%s", name)
            kwargs = {"nullable": nullable}
            if server_default is not None:
                kwargs["server_default"] = server_default
            op.add_column("lesson_runs", sa.Column(name, col_type, **kwargs))
        else:
            _require_column_compatible(
                bind, "lesson_runs", name,
                nullable=nullable, col_type=col_type, server_default=server_default,
            )

    if not _table_exists(bind, "lesson_run_battle_events"):
        logger.info("Creating table lesson_run_battle_events")
        op.create_table(
            "lesson_run_battle_events",
            sa.Column("id", sa.Integer(), primary_key=True, autoincrement=True),
            sa.Column("run_id", sa.String(64), sa.ForeignKey("lesson_runs.run_id", ondelete="CASCADE"), nullable=False),
            sa.Column("event_key", sa.String(160), nullable=False),
            sa.Column("event_type", sa.String(40), nullable=False),
            sa.Column("life_delta", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("hp_delta", sa.Integer(), nullable=False, server_default="0"),
            sa.Column("response_payload", sa.JSON(), nullable=True),
            sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
            sa.UniqueConstraint("run_id", "event_key", name="uq_lesson_run_battle_event"),
        )
    else:
        # Table exists (e.g. created by Base.metadata.create_all in 0001). Verify required schema.
        required = {
            "id": (sa.Integer(), False, None),
            "run_id": (sa.String(64), False, None),
            "event_key": (sa.String(160), False, None),
            "event_type": (sa.String(40), False, None),
            "life_delta": (sa.Integer(), False, sa.text("0")),
            "hp_delta": (sa.Integer(), False, sa.text("0")),
            "response_payload": (sa.JSON(), True, None),
            "created_at": (sa.DateTime(timezone=True), False, None),
        }
        inspector = sa.inspect(bind)
        existing = {col["name"] for col in inspector.get_columns("lesson_run_battle_events")}
        missing = sorted(set(required) - existing)
        if missing:
            raise RuntimeError(
                "lesson_run_battle_events exists but is missing required columns: " + ", ".join(missing)
            )
        for name, (col_type, nullable, default) in required.items():
            # created_at default can be now()/CURRENT_TIMESTAMP; accept model-created shape.
            if name == "created_at":
                _require_column_compatible(bind, "lesson_run_battle_events", name, nullable=nullable, col_type=col_type, server_default=None)
                continue
            _require_column_compatible(bind, "lesson_run_battle_events", name, nullable=nullable, col_type=col_type, server_default=default)
        pk = inspector.get_pk_constraint("lesson_run_battle_events") or {}
        if list(pk.get("constrained_columns") or []) != ["id"]:
            raise RuntimeError("Incompatible primary key for lesson_run_battle_events")
        _require_fk(bind, "lesson_run_battle_events", ["run_id"], "lesson_runs", ["run_id"], ondelete="CASCADE")
        if not _unique_constraint_exists(bind, "lesson_run_battle_events", "uq_lesson_run_battle_event"):
            logger.info("Creating unique constraint uq_lesson_run_battle_event")
            op.create_unique_constraint(
                "uq_lesson_run_battle_event", "lesson_run_battle_events", ["run_id", "event_key"]
            )
        else:
            _require_unique(bind, "lesson_run_battle_events", "uq_lesson_run_battle_event", ["run_id", "event_key"])

    if not _index_exists(bind, "lesson_run_battle_events", "ix_lesson_run_battle_events_run_id"):
        logger.info("Creating index ix_lesson_run_battle_events_run_id")
        op.create_index("ix_lesson_run_battle_events_run_id", "lesson_run_battle_events", ["run_id"])
    else:
        _require_index(bind, "lesson_run_battle_events", "ix_lesson_run_battle_events_run_id", ["run_id"])

    logger.info("Migration 0013_strict_battle_health completed")


def downgrade():
    bind = op.get_bind()

    if _table_exists(bind, "lesson_run_battle_events"):
        if _index_exists(bind, "lesson_run_battle_events", "ix_lesson_run_battle_events_run_id"):
            op.drop_index("ix_lesson_run_battle_events_run_id", table_name="lesson_run_battle_events")
        op.drop_table("lesson_run_battle_events")

    for col_name in (
        "damage_units_by_exercise",
        "battle_version",
        "defeated_at",
        "is_defeated",
        "enemy_hp_remaining",
        "enemy_hp_max",
        "lives_remaining",
        "max_lives",
        "strict_health",
    ):
        if _column_exists(bind, "lesson_runs", col_name):
            op.drop_column("lesson_runs", col_name)

    logger.info("Migration 0013_strict_battle_health downgrade completed")
