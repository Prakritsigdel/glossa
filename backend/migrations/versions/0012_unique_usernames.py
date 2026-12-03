"""Make usernames unique without regard to case."""

import sqlalchemy as sa
from alembic import op

revision = "0012_unique_usernames"
down_revision = "0011_account_owned_lesson_runs"
branch_labels = None
depends_on = None


def upgrade():
    bind = op.get_bind()
    users = sa.table(
        "users",
        sa.column("name", sa.String()),
    )
    duplicates = bind.execute(
        sa.select(sa.func.lower(users.c.name))
        .group_by(sa.func.lower(users.c.name))
        .having(sa.func.count() > 1)
    ).first()
    if duplicates:
        raise RuntimeError(
            "Cannot enforce unique usernames: existing accounts contain "
            "duplicate names ignoring case. Rename the duplicate accounts "
            "and run the migration again."
        )
    op.create_index(
        "uq_users_name_lower",
        "users",
        [sa.text("lower(name)")],
        unique=True,
    )


def downgrade():
    op.drop_index("uq_users_name_lower", table_name="users")
