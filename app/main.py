
from fastapi import FastAPI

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


app = FastAPI(
    title="Stall Management System",
    version="1.0"
)


# Register Routers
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
