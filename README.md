# UniEquip

University Equipment Inventory, Reservation, and Borrowing Management System.

## Stack

- Django and Django Templates
- Django REST Framework
- PostgreSQL
- drf-spectacular OpenAPI
- Chart.js
- Flutter source scaffold

## Run Django

```powershell
C:/angelo-capstone-appdev/venv/Scripts/python.exe manage.py migrate
C:/angelo-capstone-appdev/venv/Scripts/python.exe manage.py runserver 127.0.0.1:8000
```

Web interface: `http://127.0.0.1:8000/`

API documentation:

- Swagger: `http://127.0.0.1:8000/api/docs/`
- OpenAPI YAML: `schema.yml`

## Database

PostgreSQL settings are loaded from `.env`:

```text
POSTGRES_DB=equipment_inventory
POSTGRES_USER=postgres
POSTGRES_PASSWORD=your-password
POSTGRES_HOST=127.0.0.1
POSTGRES_PORT=5432
```

## API

- `POST /api/auth/login/`
- `GET /api/equipment/`
- `GET /api/equipment/qr/{asset_code}/`
- `POST /api/equipment/{id}/generate_qr/`
- `POST /api/equipment/{id}/deactivate/`
- `GET|POST /api/reservations/`
- `POST /api/reservations/{id}/approve/`
- `POST /api/reservations/{id}/reject/`
- `GET /api/transactions/`
- `POST /api/transactions/issue/`
- `POST /api/transactions/{id}/return_equipment/`
- `GET|POST /api/notifications/`
- `GET /api/reports/summary/`

## Flutter

The Flutter source scaffold is in `flutter_app/`. Install Flutter, then run:

```powershell
cd flutter_app
flutter pub get
flutter run
```

For Android Emulator API access, the app uses `http://10.0.2.2:8000/api`. Change `ApiClient.baseUrl` for a physical device or deployed server.

The Flutter SDK was not available in the workspace, so APK generation could not be executed here.

## Database Design

```mermaid
erDiagram
    UserProfile ||--|| AUTH_USER : belongs_to
    Department ||--o{ Location : contains}
    Department ||--o{ UserProfile : }
    Department ||--o{ Equipment : owns}
    Location ||--o{ Equipment : stores}
    AUTH_USER ||--o{ Reservation : makes}
    Equipment ||--o{ Reservation : reserved_for}
    Reservation ||--o| BorrowingTransaction : creates
    AUTH_USER ||--o{ BorrowingTransaction : borrows}
    Equipment ||--o{ BorrowingTransaction : borrowed_as}
    Equipment ||--o{ ConditionHistory : tracks}
    AUTH_USER ||--o{ Notification : receives}
    AUTH_USER ||--o{ AuditLog : performs}
```

## User Accounts

Create default administrator and staff/custodian accounts:

```powershell
C:/angelo-capstone-appdev/venv/Scripts/python.exe manage.py seed_users
```

Development defaults:

- Administrator: `admin` / `Admin123!`
- Staff/Custodian: `staff` / `Staff123!`

Public account registration always creates a borrower role. Administrator and staff roles are only assigned by the seeder or Django administrator.

## Tests

```powershell
C:/angelo-capstone-appdev/venv/Scripts/python.exe manage.py test inventory
```
