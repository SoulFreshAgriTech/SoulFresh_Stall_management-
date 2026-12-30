
"""add areas and link markets

Revision ID: b872c47b59bc
Revises: 22bbdd4d2791
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


revision: str = "b872c47b59bc"
down_revision: Union[str, Sequence[str], None] = "22bbdd4d2791"
branch_labels = None
depends_on = None


def upgrade() -> None:
    connection = op.get_bind()
    inspector = sa.inspect(connection)

    # 1. Create areas table only if it does not exist
    tables = inspector.get_table_names()

    if "areas" not in tables:
        op.create_table(
            "areas",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("area_name", sa.String(150), nullable=False),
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

    # Refresh inspector after table creation
    inspector = sa.inspect(connection)

    # 2. Ensure areas ID index exists
    area_indexes = [
        index["name"]
        for index in inspector.get_indexes("areas")
    ]

    if "ix_areas_id" not in area_indexes:
        op.create_index(
            "ix_areas_id",
            "areas",
            ["id"],
            unique=False
        )

    # 3. Add area_id to locations only if missing
    location_columns = [
        column["name"]
        for column in inspector.get_columns("locations")
    ]

    if "area_id" not in location_columns:
        op.add_column(
            "locations",
            sa.Column("area_id", sa.Integer(), nullable=True)
        )

    # Refresh inspector
    inspector = sa.inspect(connection)

    # 4. Ensure area_id index exists
    location_indexes = [
        index["name"]
        for index in inspector.get_indexes("locations")
    ]

    if "ix_locations_area_id" not in location_indexes:
        op.create_index(
            "ix_locations_area_id",
            "locations",
            ["area_id"],
            unique=False
        )

    # 5. Ensure named foreign key exists
    foreign_keys = inspector.get_foreign_keys("locations")

    fk_exists = any(
        fk.get("constrained_columns") == ["area_id"]
        and fk.get("referred_table") == "areas"
        for fk in foreign_keys
    )

    if not fk_exists:
        op.create_foreign_key(
            "fk_locations_area_id_areas",
            "locations",
            "areas",
            ["area_id"],
            ["id"]
        )


def downgrade() -> None:
    connection = op.get_bind()
    inspector = sa.inspect(connection)

    # Remove foreign key if present
    foreign_keys = inspector.get_foreign_keys("locations")

    for fk in foreign_keys:
        if (
            fk.get("constrained_columns") == ["area_id"]
            and fk.get("referred_table") == "areas"
        ):
            op.drop_constraint(
                fk["name"],
                "locations",
                type_="foreignkey"
            )
            break

    # Remove location index if present
    inspector = sa.inspect(connection)

    location_indexes = [
        index["name"]
        for index in inspector.get_indexes("locations")
    ]

    if "ix_locations_area_id" in location_indexes:
        op.drop_index(
            "ix_locations_area_id",
            table_name="locations"
        )

    # Remove area_id column if present
    location_columns = [
        column["name"]
        for column in inspector.get_columns("locations")
    ]

    if "area_id" in location_columns:
        op.drop_column("locations", "area_id")

    # Do not drop areas table here.
    # It may contain existing business data.
