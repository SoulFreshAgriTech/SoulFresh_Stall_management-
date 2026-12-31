
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.routes.bookings import router as booking_router
from app.routes.locations import router as location_router
from app.routes.stalls import router as stall_router
from app.routes.customers import router as customer_router
from app.routes.subadmins import router as subadmin_router
from app.routes.auth import router as auth_router
from app.routes.payments import router as payments_router
from app.routes.dashboard import router as dashboard_router
from app.routes.reports import router as reports_router
from app.routes.exports import router as exports_router
from app.routes.areas import router as area_router
from app.routes.main_location import router as main_location_router
from app.routes.day_wise import router as day_wise_router
from app.routes.imports import router as import_router
from app.routes.layouts import router as layout_router
from app.routes.location_import import router as location_import_router

app = FastAPI(
    title="Stall Management System",
    version="1.0"
)

app.add_middleware(
    CORSMiddleware,
    allow_origin_regex=r"http://(localhost|127\.0\.0\.1)(:\d+)?",
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["Content-Disposition"],
)

# Register Routers
# These two come first: "/areas/bazaars" must not be read as an area ID.
app.include_router(layout_router)
app.include_router(location_import_router)
app.include_router(booking_router)
app.include_router(location_router)
app.include_router(stall_router)
app.include_router(customer_router)
app.include_router(subadmin_router)
app.include_router(auth_router)
app.include_router(payments_router)
app.include_router(dashboard_router)
app.include_router(reports_router)
app.include_router(exports_router)
app.include_router(main_location_router)
app.include_router(area_router)
app.include_router(day_wise_router)
app.include_router(import_router)


@app.get("/")
def home():
    return {
        "message": "Welcome to Stall Management System"
    }


@app.get("/health")
def health():
    return {
        "status": "healthy",
        "message": "Stall Management API is running"
    }


@app.get("/about")
def about():
    return {
        "project": "Stall Management System",
        "version": "1.0",
        "status": "Development"
    }
