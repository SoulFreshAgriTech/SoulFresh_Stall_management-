"""add market layout type (row, curve, loop)

Revision ID: e7b3f52a90cd
Revises: c4e1a9d27f36

Adds one empty column. No existing data is changed.
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "e7b3f52a90cd"
down_revision: Union[str, Sequence[str], None] = "c4e1a9d27f36"
branch_labels = None
depends_on = None


def _location_columns():
    inspector = sa.inspect(op.get_bind())
    return {column["name"] for column in inspector.get_columns("locations")}


def upgrade() -> None:
    if "layout_type" not in _location_columns():
        op.add_column(
            "locations",
            sa.Column("layout_type", sa.String(20), nullable=True)
        )


def downgrade() -> None:
    if "layout_type" in _location_columns():
        op.drop_column("locations", "layout_type")
