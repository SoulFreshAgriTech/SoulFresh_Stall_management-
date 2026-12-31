"""add stall map positions and caretakers

Revision ID: f2a6c81d4b70
Revises: e7b3f52a90cd

Only adds empty columns. No existing data is changed.
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "f2a6c81d4b70"
down_revision: Union[str, Sequence[str], None] = "e7b3f52a90cd"
branch_labels = None
depends_on = None

NEW_COLUMNS = {
    "locations": [
        ("caretakers", sa.JSON),
        ("layout_width", sa.Integer),
        ("layout_height", sa.Integer),
        ("layout_items", sa.JSON),
    ],
    "stalls": [
        ("pos_x", sa.Float),
        ("pos_y", sa.Float),
        ("width", sa.Float),
        ("height", sa.Float),
        ("rotation", sa.Float),
    ],
}


def _existing(table):
    inspector = sa.inspect(op.get_bind())
    return {column["name"] for column in inspector.get_columns(table)}


def upgrade() -> None:
    for table, columns in NEW_COLUMNS.items():
        existing = _existing(table)

        for name, column_type in columns:
            if name not in existing:
                op.add_column(
                    table, sa.Column(name, column_type(), nullable=True)
                )


def downgrade() -> None:
    for table, columns in NEW_COLUMNS.items():
        existing = _existing(table)

        for name, _ in columns:
            if name in existing:
                op.drop_column(table, name)
