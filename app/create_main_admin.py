
from getpass import getpass

from app.database import SessionLocal
from app.models import User
from app.security import hash_password


db = SessionLocal()

try:
    existing_admin = db.query(User).filter(
        User.role == "MAIN_ADMIN"
    ).first()

    if existing_admin:
        print("Main Admin already exists.")
    else:
        name = input("Enter Main Admin name: ").strip()
        username = input("Enter Main Admin username: ").strip().lower()
        password = getpass("Enter Main Admin password: ")
        confirm_password = getpass("Confirm password: ")

        if len(name) < 2:
            raise ValueError("Name must have at least 2 characters.")

        if len(username) < 4:
            raise ValueError("Username must have at least 4 characters.")

        if len(password) < 8:
            raise ValueError("Password must have at least 8 characters.")

        if password != confirm_password:
            raise ValueError("Passwords do not match.")

        existing_user = db.query(User).filter(
            User.username == username
        ).first()

        if existing_user:
            raise ValueError("Username already exists.")

        admin = User(
            name=name,
            username=username,
            password_hash=hash_password(password),
            role="MAIN_ADMIN",
            is_active=True
        )

        db.add(admin)
        db.commit()

        print("Main Admin created successfully!")

except Exception as error:
    db.rollback()
    print("Error:", error)

finally:
    db.close()
