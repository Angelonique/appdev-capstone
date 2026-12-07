# API Endpoint Documentation

**System:** UniEquip — University Equipment Inventory, Reservation, and Borrowing Management System  
**Base URL:** `/api/`  
**Interactive Docs:** `/api/docs/` (Swagger UI) · `/api/schema/` (OpenAPI 3.0 Schema)

---

## Authentication

All endpoints (except `/api/auth/login/`, `/api/auth/register/`, and `/api/schema/`) require authentication using DRF Token Authentication:

```http
Authorization: Token <your_auth_token>
Content-Type: application/json
```

---

## 1. Authentication Endpoints

### `POST /api/auth/login/`
Authenticate a user and retrieve an API token and role.
- **Permission:** `AllowAny`
- **Request Body:**
  ```json
  {
    "username": "borrower1",
    "password": "your_password"
  }
  ```
- **Response (`200 OK`):**
  ```json
  {
    "token": "9944b09199c62bcf9418ad846dd0e4bbdfc6ee4b",
    "user_id": 5,
    "role": "borrower",
    "username": "borrower1"
  }
  ```
- **Errors:** `401 Unauthorized` if credentials are invalid.

### `POST /api/auth/register/`
Register a new public user account with `borrower` role.
- **Permission:** `AllowAny`
- **Request Body:**
  ```json
  {
    "first_name": "Jane",
    "last_name": "Doe",
    "username": "janedoe",
    "email": "janedoe@university.edu",
    "password": "StrongPassword123!",
    "confirm_password": "StrongPassword123!"
  }
  ```
- **Response (`201 Created`):**
  ```json
  {
    "token": "a1b2c3d4e5f6...",
    "user_id": 6,
    "role": "borrower",
    "username": "janedoe"
  }
  ```
- **Errors:** `400 Bad Request` on duplicate username/email, password mismatch, or weak password.

---

## 2. Equipment Endpoints

### `GET /api/equipment/`
List active equipment (paginated, 20 items per page).
- **Permission:** `IsAuthenticated`
- **Query Parameters:**
  - `search`: Search across `name`, `asset_code`, `serial_number`, `manufacturer`, `model`
  - `ordering`: `name`, `asset_code`, `created_at`
  - `category`, `condition`, `status`, `location`, `department`: Exact filters
- **Response (`200 OK`):**
  ```json
  {
    "count": 1,
    "next": null,
    "previous": null,
    "results": [
      {
        "id": 1,
        "asset_code": "EQ-001",
        "name": "Digital Projector",
        "category": "Audio Visual",
        "item_type": "",
        "serial_number": "SN-12345",
        "location": 1,
        "location_name": "Engineering Lab 201",
        "department": 1,
        "custodian": 2,
        "condition": "good",
        "status": "available",
        "is_active": true,
        "manufacturer": "Epson",
        "model": "EB-X51",
        "description": "Classroom projector",
        "qr_code": "/media/equipment_qr/EQ-001.png",
        "availability": true,
        "created_at": "2026-11-21T08:00:00Z"
      }
    ]
  }
  ```

### `POST /api/equipment/` · `GET /api/equipment/{id}/` · `PATCH /api/equipment/{id}/`
Standard CRUD operations for equipment.

### `GET /api/equipment/qr/{asset_code}/`
Look up a single active equipment item by its `asset_code`.
- **Permission:** `IsAuthenticated`
- **Response (`200 OK`):** Equipment object (same schema as above).
- **Errors:** `404 Not Found` if `asset_code` does not exist or is inactive.

### `POST /api/equipment/{id}/verify_condition/`
Verify and update equipment physical condition, logging `ConditionHistory` and `AuditLog`.
- **Permission:** `IsCustodianOrAdministrator`
- **Request Body:**
  ```json
  {
    "condition": "maintenance",
    "remarks": "Lens needs cleaning"
  }
  ```
- **Valid `condition` values:** `excellent`, `good`, `fair`, `damaged`, `maintenance`.
- **Response (`200 OK`):** Updated equipment object.

### `POST /api/equipment/{id}/deactivate/`
Soft-deactivate an equipment item (`is_active=false`, `status='inactive'`).
- **Permission:** `IsCustodianOrAdministrator`

### `POST /api/equipment/{id}/generate_qr/`
Generate and save a QR code PNG image for the equipment.
- **Permission:** `IsCustodianOrAdministrator`

---

## 3. Reservation Endpoints

### `GET /api/reservations/`
List reservations. Borrowers see only their own reservations; Custodians/Administrators see all.
- **Permission:** `IsAuthenticated`
- **Query Parameters:** `status`, `equipment`, `borrower`, `search` (`purpose`, `equipment__name`, `equipment__asset_code`)

### `POST /api/reservations/`
Create a new reservation request (automatically assigned to the authenticated user with status `pending`).
- **Permission:** `IsAuthenticated`
- **Request Body:**
  ```json
  {
    "equipment": 1,
    "start_date": "2026-12-02",
    "expected_return": "2026-12-04",
    "purpose": "Physics laboratory experiment"
  }
  ```
- **Response (`201 Created`):** Reservation object with nested `borrower_detail` and `equipment_detail`.
- **Errors:** `400 Bad Request` if equipment is unavailable, dates are invalid, or a conflicting `pending`/`approved` reservation exists.

### `POST /api/reservations/{id}/approve/`
Approve a `pending` reservation, notify the borrower, and log to `AuditLog`.
- **Permission:** `IsCustodianOrAdministrator`
- **Request Body:**
  ```json
  {
    "review_notes": "Approved for lab use"
  }
  ```

### `POST /api/reservations/{id}/reject/`
Reject a reservation, notify the borrower, and log to `AuditLog`.
- **Permission:** `IsCustodianOrAdministrator`
- **Request Body:**
  ```json
  {
    "review_notes": "Equipment scheduled for maintenance"
  }
  ```

---

## 4. Borrowing Transaction Endpoints

### `GET /api/transactions/`
List borrowing transactions. Borrowers see only their own transactions; Custodians/Administrators see all.
- **Permission:** `IsAuthenticated`
- **Query Parameters:** `status` (`approved`, `issued`, `returned`, `overdue`, `cancelled`), `equipment`, `borrower`

### `GET /api/transactions/borrowers/`
List or search active user accounts for walk-in issuance.
- **Permission:** `IsCustodianOrAdministrator`
- **Query Parameters:** `search` (matches `username`, `first_name`, `last_name`, `email`)

### `POST /api/transactions/issue/`
Issue equipment to a borrower—either from an **approved reservation** or as a **walk-in issuance**.
- **Permission:** `IsCustodianOrAdministrator`
- **Option A — From Approved Reservation:**
  ```json
  {
    "reservation": 12,
    "initial_condition": "good"
  }
  ```
- **Option B — Walk-in Issuance (no reservation):**
  ```json
  {
    "equipment": 1,
    "borrower": 5,
    "expected_return": "2026-12-05",
    "initial_condition": "good"
  }
  ```
  *(Note: `borrower_username` may be passed instead of `borrower`.)*
- **Response (`201 Created`):** Created `BorrowingTransaction` object. Equipment status is updated to `borrowed`.

### `POST /api/transactions/{id}/return_equipment/`
Process equipment return, record condition, complete any linked reservation, notify the borrower, and log to `AuditLog`.
- **Permission:** `IsCustodianOrAdministrator`
- **Request Body:**
  ```json
  {
    "returned_condition": "good",
    "remarks": "All accessories intact"
  }
  ```
- **Response (`200 OK`):** Updated `BorrowingTransaction` object (`status: "returned"`).

---

## 5. Notification Endpoints

### `GET /api/notifications/`
List notifications for the authenticated user, ordered newest first.
- **Permission:** `IsAuthenticated`

### `POST /api/notifications/{id}/read/`
Mark a notification as read (`is_read = true`).
- **Permission:** `IsAuthenticated`

---

## 6. Reports Endpoint

### `GET /api/reports/summary/`
Return inventory counts, utilization transactions, overdue count, and category distribution.
- **Permission:** `IsAuthenticated`
- **Response (`200 OK`):**
  ```json
  {
    "inventory": {
      "total": 24,
      "available": 18,
      "borrowed": 4,
      "maintenance": 2
    },
    "utilization_transactions": 15,
    "overdue": 1,
    "category_distribution": [
      { "category": "Laboratory", "total": 10 },
      { "category": "Audio Visual", "total": 8 }
    ]
  }
  ```
