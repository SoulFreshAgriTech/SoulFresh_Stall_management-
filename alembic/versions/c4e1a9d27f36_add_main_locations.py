"""add main locations, link areas, sync customer columns

Revision ID: c4e1a9d27f36
Revises: b872c47b59bc

WARNING: upgrade() permanently deletes customers.partnership_structure
and its data. Take a database backup first.
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "c4e1a9d27f36"
down_revision: Union[str, Sequence[str], None] = "b872c47b59bc"
branch_labels = None
depends_on = None


# Every step checks the database first, so it is safe to run even if
# some of these tables or columns were already created by hand.

def _columns(table):
    inspector = sa.inspect(op.get_bind())
    return {column["name"] for column in inspector.get_columns(table)}


def _indexes(table):
    inspector = sa.inspect(op.get_bind())
    return {index["name"] for index in inspector.get_indexes(table)}


def _main_location_fk():
    inspector = sa.inspect(op.get_bind())

    for fk in inspector.get_foreign_keys("areas"):
        if (
            fk.get("constrained_columns") == ["main_location_id"]
            and fk.get("referred_table") == "main_locations"
        ):
            return fk["name"]

    return None


def upgrade() -> None:
    # 1. main_locations table
    if not sa.inspect(op.get_bind()).has_table("main_locations"):
        op.create_table(
            "main_locations",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("name", sa.String(150), nullable=False, unique=True),
            sa.Column("city", sa.String(100), nullable=False),
            sa.Column(
                "state",
                sa.String(100),
                nullable=False,
                server_default="Maharashtra"
            ),
            sa.Column("description", sa.String(255), nullable=True),
            sa.Column(
                "is_active",
                sa.Boolean(),
                nullable=False,
                server_default=sa.text("1")
            )
        )

    if "ix_main_locations_id" not in _indexes("main_locations"):
        op.create_index("ix_main_locations_id", "main_locations", ["id"])

    # 2. areas.main_location_id -> main_locations.id
    # Nullable, because existing areas are linked afterwards.
    if "main_location_id" not in _columns("areas"):
        op.add_column(
            "areas",
            sa.Column("main_location_id", sa.Integer(), nullable=True)
        )

    if "ix_areas_main_location_id" not in _indexes("areas"):
        op.create_index(
            "ix_areas_main_location_id", "areas", ["main_location_id"]
        )

    if _main_location_fk() is None:
        op.create_foreign_key(
            "fk_areas_main_location_id_main_locations",
            "areas",
            "main_locations",
            ["main_location_id"],
            ["id"]
        )

    # 3. customers: add the column the code uses, drop the unused one
    customer_columns = _columns("customers")

    if "aadhaar_last4" not in customer_columns:
        op.add_column(
            "customers",
            sa.Column("aadhaar_last4", sa.String(4), nullable=True)
        )

    if "partnership_structure" in customer_columns:
        op.drop_column("customers", "partnership_structure")


def downgrade() -> None:
    # Brings the old column back empty; its data comes only from a backup.
    if "partnership_structure" not in _columns("customers"):
        op.add_column(
            "customers",
            sa.Column("partnership_structure", sa.String(100), nullable=True)
        )

    fk_name = _main_location_fk()

    if fk_name:
        op.drop_constraint(fk_name, "areas", type_="foreignkey")

    if "ix_areas_main_location_id" in _indexes("areas"):
        op.drop_index("ix_areas_main_location_id", table_name="areas")

    if "main_location_id" in _columns("areas"):
        op.drop_column("areas", "main_location_id")

    # main_locations and aadhaar_last4 are kept on purpose:
    # they may contain business data.
