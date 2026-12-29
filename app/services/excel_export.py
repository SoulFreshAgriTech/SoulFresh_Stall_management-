
from datetime import date, datetime, time, timedelta
from io import BytesIO
import json

from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
from openpyxl.utils import get_column_letter
from sqlalchemy import func

from app.models.location import Location
from app.models.stall import Stall
from app.models.booking import Booking
from app.models.booking_history import BookingHistory
from app.models.payment import Payment
from app.models.customer import Customer
from app.models.user import User


SHEET_NAMES = [
    "Market Opening & Setup",
    "Stall Master",
    "Stall Arrangement",
    "Booking Register",
    "Booking History",
    "Payment Register",
    "Booking Payment Summary",
    "Location Summary",
    "Available Stall",
    "Daily Collection",
    "Customer Booking History",
    "Stall Occupancy",
    "Cancelled Booking",
]


def _value(value):
    """Convert database values into Excel-safe values."""
    if isinstance(value, (dict, list)):
        return json.dumps(value, ensure_ascii=False, default=str)
    if isinstance(value, memoryview):
        return bool(value)
    return value


def _booking_query(db, start_date=None, end_date=None):
    query = (
        db.query(Booking, Customer, Location, Stall)
        .join(Customer, Booking.customer_id == Customer.id)
        .join(Location, Booking.location_id == Location.id)
        .join(Stall, Booking.stall_id == Stall.id)
    )

    if start_date:
        query = query.filter(Booking.booking_date >= start_date)
    if end_date:
        query = query.filter(Booking.booking_date <= end_date)

    return query


def _payment_query(db, start_date=None, end_date=None):
    query = (
        db.query(Payment, Booking, Customer, Location, User)
        .join(Booking, Payment.booking_id == Booking.id)
        .join(Customer, Booking.customer_id == Customer.id)
        .join(Location, Booking.location_id == Location.id)
        .join(User, Payment.received_by == User.id)
    )

    if start_date:
        query = query.filter(
            Payment.payment_date >= datetime.combine(start_date, time.min)
        )
    if end_date:
        query = query.filter(
            Payment.payment_date < datetime.combine(
                end_date + timedelta(days=1), time.min
            )
        )

    return query


def _total_paid(db, booking_id):
    value = (
        db.query(func.coalesce(func.sum(Payment.amount), 0))
        .filter(Payment.booking_id == booking_id)
        .scalar()
    )
    return value or 0


def _make_sheets(db, start_date=None, end_date=None):
    sheets = {}

    # 1. Market Opening & Setup
    rows = []
    for location in db.query(Location).order_by(Location.location_name).all():
        rows.append([
            location.id,
            location.location_name,
            location.address,
            location.city,
            location.market_type,
            _value(location.opening_days),
            location.planned_opening_date,
            location.actual_opening_date,
            "Active" if location.is_active else "Inactive",
            "Open" if location.is_booking_open else "Closed",
        ])
    sheets["Market Opening & Setup"] = (
        ["Location ID", "Market Name", "Address", "City", "Market Type",
         "Opening Days", "Planned Opening Date", "Actual Opening Date",
         "Active Status", "Booking Status"],
        rows,
    )

    # 2. Stall Master
    rows = []
    for stall, location in (
            db.query(Stall, Location)
                    .join(Location, Stall.location_id == Location.id)
                    .order_by(Location.location_name, Stall.stall_number)
                    .all()
    ):
        rows.append([
            stall.id, location.location_name, location.city,
            stall.stall_number, stall.stall_size, stall.category,
            stall.total_table_count,
            "Active" if stall.is_active else "Inactive",
        ])
    sheets["Stall Master"] = (
        ["Stall ID", "Market Name", "City", "Stall Number", "Stall Size",
         "Category", "Total Table Capacity", "Status"],
        rows,
    )

    # 3. Stall Arrangement
    # The current database has no physical row/column/position fields.
    rows = []
    for stall, location in (
            db.query(Stall, Location)
                    .join(Location, Stall.location_id == Location.id)
                    .order_by(Location.location_name, Stall.stall_number)
                    .all()
    ):
        rows.append([
            location.location_name, location.city, stall.stall_number,
            stall.stall_size, stall.category, stall.total_table_count,
            "Active" if stall.is_active else "Inactive",
            "Physical layout position is not recorded",
        ])
    sheets["Stall Arrangement"] = (
        ["Market Name", "City", "Stall Number", "Stall Size", "Category",
         "Table Capacity", "Status", "Arrangement Note"],
        rows,
    )

    # 4. Booking Register
    rows = []
    for booking, customer, location, stall in _booking_query(
            db, start_date, end_date
    ).order_by(Booking.booking_date.desc(), Booking.id.desc()).all():
        rows.append([
            booking.id, booking.booking_date, customer.id, customer.name,
            customer.mobile, location.location_name, stall.stall_number,
            booking.table_count, booking.stall_charge,
            booking.per_table_charge, booking.total_charges,
            booking.booking_status, booking.created_by, booking.created_at,
        ])
    sheets["Booking Register"] = (
        ["Booking ID", "Booking Date", "Customer ID", "Customer Name",
         "Mobile Number", "Market Name", "Stall Number", "Table Count",
         "Stall Charge", "Per Table Charge", "Total Charges",
         "Booking Status", "Created By User ID", "Created At"],
        rows,
    )

    # 5. Booking History
    query = (
        db.query(BookingHistory, Booking, User)
        .join(Booking, BookingHistory.booking_id == Booking.id)
        .join(User, BookingHistory.changed_by == User.id)
    )
    if start_date:
        query = query.filter(
            BookingHistory.changed_at >= datetime.combine(start_date, time.min)
        )
    if end_date:
        query = query.filter(
            BookingHistory.changed_at < datetime.combine(
                end_date + timedelta(days=1), time.min
            )
        )

    rows = []
    for history, booking, user in query.order_by(
            BookingHistory.changed_at.desc()
    ).all():
        rows.append([
            history.id, history.booking_id, booking.booking_date,
            history.action, user.name, user.username,
            _value(history.old_values), _value(history.new_values),
            history.changed_at,
        ])
    sheets["Booking History"] = (
        ["History ID", "Booking ID", "Booking Date", "Action",
         "Changed By", "Username", "Old Values", "New Values", "Changed At"],
        rows,
    )

    # 6. Payment Register
    rows = []
    for payment, booking, customer, location, user in _payment_query(
            db, start_date, end_date
    ).order_by(Payment.payment_date.desc(), Payment.id.desc()).all():
        rows.append([
            payment.id, booking.id, customer.name, customer.mobile,
            location.location_name, booking.booking_date, payment.amount,
            payment.payment_date, payment.payment_mode, user.name,
            payment.notes,
        ])
    sheets["Payment Register"] = (
        ["Payment ID", "Booking ID", "Customer Name", "Mobile Number",
         "Market Name", "Booking Date", "Payment Amount", "Payment Date",
         "Payment Mode", "Received By", "Notes"],
        rows,
    )

    # 7. Booking Payment Summary
    rows = []
    for booking, customer, location, stall in _booking_query(
            db, start_date, end_date
    ).order_by(Booking.booking_date.desc()).all():
        paid = _total_paid(db, booking.id)
        pending = max(booking.total_charges - paid, 0)
        rows.append([
            booking.id, booking.booking_date, customer.name, customer.mobile,
            location.location_name, stall.stall_number,
            booking.booking_status, booking.total_charges, paid, pending,
            "PAID" if pending == 0 else ("PARTIALLY PAID" if paid > 0 else "UNPAID"),
        ])
    sheets["Booking Payment Summary"] = (
        ["Booking ID", "Booking Date", "Customer Name", "Mobile Number",
         "Market Name", "Stall Number", "Booking Status", "Total Charges",
         "Total Paid", "Pending Amount", "Payment Status"],
        rows,
    )

    # 8. Location Summary
    rows = []
    for location in db.query(Location).order_by(Location.location_name).all():
        bq = db.query(Booking).filter(Booking.location_id == location.id)
        if start_date:
            bq = bq.filter(Booking.booking_date >= start_date)
        if end_date:
            bq = bq.filter(Booking.booking_date <= end_date)
        bookings = bq.all()

        confirmed = [
            b for b in bookings
            if b.booking_status == "CONFIRMED"
        ]

        cancelled = [
            b for b in bookings
            if b.booking_status == "CANCELLED"
        ]

        confirmed_amount = sum(
            (b.total_charges for b in confirmed), 0
        )

        # Payment collection within selected payment date range
        payment_q = (
            db.query(Payment)
            .join(Booking, Payment.booking_id == Booking.id)
            .filter(Booking.location_id == location.id)
        )

        if start_date:
            payment_q = payment_q.filter(
                Payment.payment_date >= datetime.combine(
                    start_date, time.min
                )
            )

        if end_date:
            payment_q = payment_q.filter(
                Payment.payment_date < datetime.combine(
                    end_date + timedelta(days=1), time.min
                )
            )

        payments = payment_q.all()

        collection = sum(
            (p.amount for p in payments), 0
        )

        # Pending balance for selected confirmed bookings
        pending = sum(
            (
                max(b.total_charges - _total_paid(db, b.id), 0)
                for b in confirmed
            ),
            0
        )

        rows.append([
            location.id, location.location_name, location.city,
            len(bookings), len(confirmed), len(cancelled),
            confirmed_amount, collection, pending,
            "Active" if location.is_active else "Inactive",
        ])
    sheets["Location Summary"] = (
        ["Location ID", "Market Name", "City", "Total Bookings",
         "Confirmed Bookings", "Cancelled Bookings",
         "Confirmed Booking Amount", "Payment Collection",
         "Pending Amount", "Location Status"],
        rows,
    )

    # 9. Available Stall
    availability_date = start_date or date.today()
    rows = []
    stalls = (
        db.query(Stall, Location)
        .join(Location, Stall.location_id == Location.id)
        .filter(Stall.is_active.is_(True), Location.is_active.is_(True))
        .order_by(Location.location_name, Stall.stall_number)
        .all()
    )
    for stall, location in stalls:
        booking = db.query(Booking).filter(
            Booking.stall_id == stall.id,
            Booking.booking_date == availability_date,
            Booking.booking_status == "CONFIRMED",
            ).first()
        if booking is None:
            rows.append([
                availability_date, location.location_name, location.city,
                stall.stall_number, stall.stall_size, stall.category,
                stall.total_table_count,
                "Available" if location.is_booking_open else "Booking Closed",
            ])
    sheets["Available Stall"] = (
        ["Availability Date", "Market Name", "City", "Stall Number",
         "Stall Size", "Category", "Table Capacity", "Availability Status"],
        rows,
    )

    # 10. Daily Collection
    rows = []
    for payment, booking, customer, location, user in _payment_query(
            db, start_date, end_date
    ).order_by(Payment.payment_date, Payment.id).all():
        rows.append([
            payment.payment_date.date() if payment.payment_date else None,
            payment.payment_date, location.location_name, booking.id,
            customer.name, customer.mobile, payment.amount,
            payment.payment_mode, user.name,
        ])
    sheets["Daily Collection"] = (
        ["Collection Date", "Payment Date & Time", "Market Name",
         "Booking ID", "Customer Name", "Mobile Number", "Amount",
         "Payment Mode", "Received By"],
        rows,
    )

    # 11. Customer Booking History
    rows = []
    for booking, customer, location, stall in _booking_query(
            db, start_date, end_date
    ).order_by(Customer.name, Booking.booking_date.desc()).all():
        paid = _total_paid(db, booking.id)
        rows.append([
            customer.id, customer.name, customer.mobile,
            customer.business_name, booking.id, location.location_name,
            stall.stall_number, booking.booking_date, booking.table_count,
            booking.stall_charge, booking.per_table_charge,
            booking.total_charges, paid,
            max(booking.total_charges - paid, 0),
            booking.booking_status,
        ])
    sheets["Customer Booking History"] = (
        ["Customer ID", "Customer Name", "Mobile Number", "Business Name",
         "Booking ID", "Market Name", "Stall Number", "Booking Date",
         "Table Count", "Stall Charge", "Per Table Charge", "Total Charges",
         "Total Paid", "Pending Amount", "Booking Status"],
        rows,
    )

    # 12. Stall Occupancy
    rows = []
    for stall, location in (
            db.query(Stall, Location)
                    .join(Location, Stall.location_id == Location.id)
                    .order_by(Location.location_name, Stall.stall_number)
                    .all()
    ):
        bq = db.query(Booking).filter(
            Booking.stall_id == stall.id,
            Booking.booking_status == "CONFIRMED",
            )
        if start_date:
            bq = bq.filter(Booking.booking_date >= start_date)
        if end_date:
            bq = bq.filter(Booking.booking_date <= end_date)

        bookings = bq.order_by(Booking.booking_date).all()
        if bookings:
            for booking in bookings:
                rows.append([
                    location.location_name, stall.stall_number,
                    booking.booking_date, booking.id, booking.table_count,
                    stall.total_table_count,
                    max(stall.total_table_count - booking.table_count, 0),
                    "Occupied",
                ])
        else:
            rows.append([
                location.location_name, stall.stall_number, None, None,
                0, stall.total_table_count, stall.total_table_count,
                "No confirmed booking in selected period",
            ])
    sheets["Stall Occupancy"] = (
        ["Market Name", "Stall Number", "Booking Date", "Booking ID",
         "Tables Booked", "Total Table Capacity", "Remaining Tables",
         "Occupancy Status"],
        rows,
    )

    # 13. Cancelled Booking
    rows = []
    for booking, customer, location, stall in _booking_query(
            db, start_date, end_date
    ).filter(Booking.booking_status == "CANCELLED").order_by(
        Booking.booking_date.desc()
    ).all():
        rows.append([
            booking.id, booking.booking_date, customer.name,
            customer.mobile, location.location_name, stall.stall_number,
            booking.table_count, booking.total_charges,
            booking.created_by, booking.updated_by, booking.updated_at,
            booking.booking_status,
        ])
    sheets["Cancelled Booking"] = (
        ["Booking ID", "Booking Date", "Customer Name", "Mobile Number",
         "Market Name", "Stall Number", "Table Count", "Total Charges",
         "Created By User ID", "Last Updated By User ID", "Updated At",
         "Booking Status"],
        rows,
    )

    return sheets


def create_excel_export(db, selected_sheets, start_date=None, end_date=None):
    if start_date and end_date and start_date > end_date:
        raise ValueError("Start date cannot be greater than end date")

    if not selected_sheets:
        raise ValueError("Select at least one sheet")

    invalid = set(selected_sheets) - set(SHEET_NAMES)
    if invalid:
        raise ValueError(f"Invalid sheet name(s): {', '.join(sorted(invalid))}")

    all_sheets = _make_sheets(db, start_date, end_date)

    workbook = Workbook()
    workbook.remove(workbook.active)

    for sheet_name in SHEET_NAMES:
        if sheet_name not in selected_sheets:
            continue

        headers, rows = all_sheets[sheet_name]
        worksheet = workbook.create_sheet(title=sheet_name[:31])
        worksheet.append(headers)

        for row in rows:
            worksheet.append([_value(item) for item in row])

        worksheet.freeze_panes = "A2"
        worksheet.auto_filter.ref = worksheet.dimensions

        for cell in worksheet[1]:
            cell.font = Font(bold=True, color="FFFFFF")
            cell.fill = PatternFill("solid", fgColor="1F4E78")
            cell.alignment = Alignment(horizontal="center", vertical="center")

        for column_cells in worksheet.columns:
            max_length = max(
                (len(str(cell.value)) if cell.value is not None else 0)
                for cell in column_cells
            )
            column_letter = get_column_letter(column_cells[0].column)
            worksheet.column_dimensions[column_letter].width = min(
                max(max_length + 2, 12), 35
            )

        worksheet.sheet_view.showGridLines = False

    output = BytesIO()
    workbook.save(output)
    output.seek(0)
    return output
