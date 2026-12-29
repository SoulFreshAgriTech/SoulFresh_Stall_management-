
"""add market schedule fields

Revision ID: abd74e461815
Revises: d2326de63939
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = 'abd74e461815'
down_revision: Union[str, Sequence[str], None] = 'd2326de63939'
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()

    inspector = sa.inspect(bind)
    existing_columns = {
        column["name"]
        for column in inspector.get_columns("locations")
    }

    if "market_type" not in existing_columns:
        op.add_column(
            "locations",
            sa.Column("market_type", sa.String(20), nullable=True)
        )

    if "opening_days" not in existing_columns:
        op.add_column(
            "locations",
            sa.Column("opening_days", sa.JSON(), nullable=True)
        )

    if "planned_opening_date" not in existing_columns:
        op.add_column(
            "locations",
            sa.Column("planned_opening_date", sa.Date(), nullable=True)
        )

    if "actual_opening_date" not in existing_columns:
        op.add_column(
            "locations",
            sa.Column("actual_opening_date", sa.Date(), nullable=True)
        )


def downgrade() -> None:
    bind = op.get_bind()

    inspector = sa.inspect(bind)
    existing_columns = {
        column["name"]
        for column in inspector.get_columns("locations")
    }

    for column_name in [
        "actual_opening_date",
        "planned_opening_date",
        "opening_days",
        "market_type"
    ]:
        if column_name in existing_columns:
            op.drop_column("locations", column_name)
