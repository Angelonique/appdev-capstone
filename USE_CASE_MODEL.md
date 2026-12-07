# Use-Case Model with Essential Use-Case Descriptions

**System:** UniEquip — University Equipment Inventory, Reservation, and Borrowing Management System  
**Platforms:** Django Web Application & Flutter Mobile Application

---

## 1. Actors

| Actor | Description | Primary Platform |
| :--- | :--- | :--- |
| **Borrower** | Student or faculty member who browses equipment, scans QR codes, requests reservations, and tracks borrowing history. | Flutter Mobile App, Web |
| **Custodian** | Staff member responsible for reviewing reservations, issuing reserved or walk-in equipment, processing returns, verifying condition, and managing inventory. | Web, Flutter Mobile App |
| **Administrator** | System administrator with full Custodian capabilities plus user management, audit log oversight, and system-wide reporting. | Web, Flutter Mobile App |

---

## 2. Use-Case Model Diagram

```mermaid
flowchart LR
    B(["Borrower"])
    C(["Custodian"])
    A(["Administrator"])

    subgraph UniEquip["UniEquip System"]
        UC1["UC-01: Register Borrower Account"]
        UC2["UC-02: Sign In / Sign Out"]
        UC3["UC-03: Browse & Search Equipment"]
        UC4["UC-04: Scan Equipment QR Code"]
        UC5["UC-05: Request Reservation"]
        UC6["UC-06: Track Bookings & History"]
        UC7["UC-07: Approve / Reject Reservation"]
        UC8["UC-08: Issue Reserved Equipment"]
        UC9["UC-09: Issue to Walk-in Borrower"]
        UC10["UC-10: Process Return & Verify Condition"]
        UC11["UC-11: Manage Inventory & QR Codes"]
        UC12["UC-12: View Reports & Overdue Escalations"]
        UC13["UC-13: Manage Users & Audit Logs"]
    end

    B --> UC1
    B --> UC2
    B --> UC3
    B --> UC4
    B --> UC5
    B --> UC6

    C --> UC2
    C --> UC3
    C --> UC7
    C --> UC8
    C --> UC9
    C --> UC10
    C --> UC11
    C --> UC12

    A --> C
    A --> UC13
```

---

## 3. Essential Use-Case Descriptions

### UC-01: Register Borrower Account
- **Primary Actor:** Borrower
- **Goal:** Create a new public account with Borrower access.
- **Preconditions:** User does not yet have an account.
- **Main Success Scenario:**
  1. User opens the registration screen on Web (`/register/`) or Mobile (`RegisterPage`).
  2. User enters first name, last name, username, email address, password, and password confirmation.
  3. System validates uniqueness of username/email and password strength.
  4. System creates the user with `Borrower` role and authenticates the session/token.
- **Extensions:**
  - *3a.* Passwords do not match or username/email already exists → System displays validation error.
- **Postconditions:** Borrower account is created and signed in.

---

### UC-02: Sign In / Sign Out
- **Primary Actor:** Borrower, Custodian, Administrator
- **Goal:** Authenticate into the system and persist or clear session state.
- **Preconditions:** User has a registered account.
- **Main Success Scenario:**
  1. User enters username and password.
  2. System verifies credentials and returns a session (Web) or auth token + role (Mobile).
  3. System routes the user to their role-appropriate workspace.
  4. On sign-out (with confirmation on Mobile), the system clears the active session/token.
- **Extensions:**
  - *2a.* Invalid credentials → System displays an authentication error.
- **Postconditions:** User is authenticated or cleanly signed out.

---

### UC-03: Browse & Search Equipment
- **Primary Actor:** Borrower, Custodian, Administrator
- **Goal:** View equipment inventory, location, condition, and real-time availability.
- **Preconditions:** User is authenticated.
- **Main Success Scenario:**
  1. User opens the Equipment Inventory page.
  2. User searches by name, asset code, serial number, or model, and/or filters by availability or category.
  3. System displays matching equipment with status, condition, and location.
  4. User selects an item to view full details (asset code, location, manufacturer, model, description).
- **Postconditions:** User sees accurate equipment availability and details.

---

### UC-04: Scan Equipment QR Code
- **Primary Actor:** Borrower
- **Goal:** Quickly look up an equipment item by scanning its QR label or entering its asset code.
- **Preconditions:** User is authenticated on the Mobile app with camera permission (or uses manual asset code lookup).
- **Main Success Scenario:**
  1. Borrower opens the **Scan** tab and points the camera at an equipment QR code (or enters the asset code).
  2. System extracts the asset code and queries `/api/equipment/qr/<asset_code>/`.
  3. System automatically opens the equipment detail sheet showing location, condition, and availability.
- **Extensions:**
  - *2a.* Asset code is not found → System displays an "Equipment not found" message.
- **Postconditions:** Equipment details and reserve/track actions are presented to the borrower.

---

### UC-05: Request Equipment Reservation
- **Primary Actor:** Borrower
- **Goal:** Reserve an available piece of equipment for a specified date range and purpose.
- **Preconditions:** User is authenticated as a Borrower; target equipment is active and `available`.
- **Main Success Scenario:**
  1. Borrower selects **Reserve** on an available equipment item.
  2. Borrower selects `start_date`, `expected_return`, and enters `purpose`.
  3. System validates that `start_date <= expected_return` and checks for conflicting `pending`/`approved` reservations.
  4. System creates a `Reservation` with status `pending`.
- **Extensions:**
  - *3a.* Conflicting reservation or invalid date range → System rejects the request with a validation message.
- **Postconditions:** A `pending` reservation is recorded and visible to Custodians.

---

### UC-06: Track Reservations & Borrowing History
- **Primary Actor:** Borrower
- **Goal:** Monitor reservation approval status and active/past borrowing transactions.
- **Preconditions:** User is authenticated as a Borrower.
- **Main Success Scenario:**
  1. Borrower opens **My Bookings** (Mobile) or **Reservations / My Borrowing History** (Web).
  2. System displays the borrower's reservations (`pending`, `approved`, `rejected`, `completed`) and borrowing transactions (`issued`, `overdue`, `returned`).
  3. Borrower filters by status or views custodian review notes and due dates.
- **Postconditions:** Borrower has up-to-date visibility into their bookings and loans.

---

### UC-07: Approve or Reject Reservation Requests
- **Primary Actor:** Custodian, Administrator
- **Goal:** Review pending borrower reservation requests.
- **Preconditions:** At least one `pending` reservation exists.
- **Main Success Scenario:**
  1. Staff opens **Reservations** (Web) or **Operations → Approve** (Mobile).
  2. Staff selects **Approve** or **Reject** (optionally adding review notes).
  3. System updates the reservation status, notifies the borrower, and records an `AuditLog` entry.
- **Postconditions:** Approved reservations are queued for issuance; rejected requests are closed.

---

### UC-08: Issue Reserved Equipment
- **Primary Actor:** Custodian, Administrator
- **Goal:** Dispatch approved equipment to the borrower and record its initial condition.
- **Preconditions:** Reservation has status `approved` and has not yet been issued.
- **Main Success Scenario:**
  1. Staff opens **Issuance & Returns** (Web) or **Operations → Issue** (Mobile).
  2. Staff selects the initial equipment condition and confirms issuance.
  3. System creates a `BorrowingTransaction` (`issued`), updates equipment status to `borrowed`, and logs `ConditionHistory` and `AuditLog`.
- **Postconditions:** Equipment is marked `borrowed` and tracked as an active loan.

---

### UC-09: Issue Equipment to Walk-in Borrower
- **Primary Actor:** Custodian, Administrator
- **Goal:** Issue available equipment directly to a walk-in borrower without a prior reservation.
- **Preconditions:** Equipment is `available`; borrower has an active account.
- **Main Success Scenario:**
  1. Staff opens the **Equipment** tab on Mobile and taps **Issue Walk-in** on an available item.
  2. Staff selects the borrower account (or enters username), picks an expected return date, and selects initial condition.
  3. System creates a `BorrowingTransaction` (`reservation=None`, `status='issued'`), sets equipment status to `borrowed`, and logs `ConditionHistory` and `AuditLog`.
- **Postconditions:** Equipment is issued to the walk-in borrower.

---

### UC-10: Process Return & Verify Condition
- **Primary Actor:** Custodian, Administrator
- **Goal:** Record equipment return, verify its physical condition, and update inventory availability.
- **Preconditions:** An active (`issued` or `overdue`) `BorrowingTransaction` exists.
- **Main Success Scenario:**
  1. Staff opens **Issuance & Returns → Active & Overdue Returns** or **Overdue** (Web) / **Operations → Return** (Mobile).
  2. Staff selects the returned condition (`excellent`, `good`, `fair`, `damaged`, `maintenance`) and enters optional inspection remarks.
  3. System marks the transaction `returned` with `actual_return` timestamp, updates equipment status (`maintenance` if damaged/maintenance, otherwise `available`), completes any linked reservation, and logs `ConditionHistory`, `Notification`, and `AuditLog`.
- **Postconditions:** Loan is closed and equipment status/condition reflects its verified state.

---

### UC-11: Manage Equipment Inventory & QR Codes
- **Primary Actor:** Custodian, Administrator
- **Goal:** Register, edit, export, and generate QR labels for equipment assets.
- **Preconditions:** User is authenticated as Custodian or Administrator on Web.
- **Main Success Scenario:**
  1. Staff adds or edits equipment details (asset code, name, category, location, condition, status, description).
  2. Staff generates or downloads a QR code label for the asset, or exports inventory to CSV.
  3. System persists changes and logs actions to `AuditLog`.
- **Postconditions:** Inventory records and QR labels are up to date.

---

### UC-12: View Reports & Overdue Escalations
- **Primary Actor:** Custodian, Administrator
- **Goal:** Monitor inventory balances, borrowing trends, utilization rates, and overdue loans.
- **Preconditions:** User is authenticated as Custodian or Administrator on Web.
- **Main Success Scenario:**
  1. Staff opens **Dashboard** or **Reports & Analytics** (`/reports/`).
  2. System displays live KPIs, monthly borrowing trends, inventory status balances, top utilized equipment, recent borrowing activity, and overdue items.
- **Postconditions:** Staff has actionable operational insights.

---

### UC-13: Manage Users & View Audit Logs
- **Primary Actor:** Administrator
- **Goal:** Oversee user accounts/roles and review system audit trails.
- **Preconditions:** User is authenticated as Administrator on Web.
- **Main Success Scenario:**
  1. Administrator opens **User Management** (`/users/`) to view registered users and their roles (`Administrator`, `Custodian`, `Borrower`).
  2. Administrator opens **Audit Logs** (`/audit-logs/`) to inspect timestamped system actions.
- **Postconditions:** System governance and accountability are maintained.
