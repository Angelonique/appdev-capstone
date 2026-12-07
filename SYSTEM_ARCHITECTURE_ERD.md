# System Architecture Diagram, ERD, and Data Dictionary

**System:** UniEquip — University Equipment Inventory, Reservation, and Borrowing Management System

---

## 1. System Architecture Diagram

```mermaid
flowchart LR
    subgraph Clients["Client Layer"]
        Web["Web Browser (Desktop)\nBorrowers, Custodians, Administrators"]
        Mobile["Flutter Mobile App (Android)\nBorrowers & Custodians"]
    end

    subgraph Backend["Application Layer (Django 6.1.3)"]
        MW["MobileApkPromptMiddleware\n(Redirects mobile web to APK download)"]
        WebViews["Django Template Views\n(Session Auth + SweetAlert2 + Chart.js)"]
        DRF["Django REST Framework\n(Token Auth + Role Permissions)"]
    end

    subgraph Data["Data & Storage Layer"]
        PG[("PostgreSQL Database\n(equipment_inventory)")]
        Media["Media Storage\n(QR Code PNGs & APK)"]
    end

    Web --> MW --> WebViews
    Mobile -->|"HTTPS / JSON + Token"| DRF
    WebViews --> PG
    DRF --> PG
    WebViews --> Media
    DRF --> Media
```

---

## 2. Entity-Relationship Diagram (ERD)

```mermaid
erDiagram
    AUTH_USER ||--|| USER_PROFILE : "has"
    DEPARTMENT ||--o{ USER_PROFILE : "assigns"
    DEPARTMENT ||--o{ LOCATION : "contains"
    DEPARTMENT ||--o{ EQUIPMENT : "owns"
    LOCATION ||--o{ EQUIPMENT : "stores"
    AUTH_USER ||--o{ EQUIPMENT : "custodian_of"
    AUTH_USER ||--o{ RESERVATION : "requests"
    EQUIPMENT ||--o{ RESERVATION : "reserved_in"
    RESERVATION ||--o| BORROWING_TRANSACTION : "fulfilled_by"
    AUTH_USER ||--o{ BORROWING_TRANSACTION : "borrows"
    EQUIPMENT ||--o{ BORROWING_TRANSACTION : "loaned_in"
    EQUIPMENT ||--o{ CONDITION_HISTORY : "tracks"
    AUTH_USER ||--o{ CONDITION_HISTORY : "recorded_by"
    AUTH_USER ||--o{ NOTIFICATION : "receives"
    AUTH_USER ||--o{ AUDIT_LOG : "performs"

    AUTH_USER {
        int id PK
        string username
        string email
        string first_name
        string last_name
        string password
        boolean is_active
        boolean is_superuser
    }

    USER_PROFILE {
        int id PK
        int user_id FK
        string role
        int department_id FK
    }

    DEPARTMENT {
        int id PK
        string name
    }

    LOCATION {
        int id PK
        string name
        int department_id FK
    }

    EQUIPMENT {
        int id PK
        string asset_code UK
        string name
        string category
        string serial_number
        string item_type
        boolean is_active
        string qr_code
        int location_id FK
        int department_id FK
        int custodian_id FK
        string condition
        string status
        string manufacturer
        string model
        text description
        datetime created_at
    }

    RESERVATION {
        int id PK
        int borrower_id FK
        int equipment_id FK
        datetime requested_at
        date start_date
        date expected_return
        text purpose
        string status
        text review_notes
    }

    BORROWING_TRANSACTION {
        int id PK
        int reservation_id FK
        int borrower_id FK
        int equipment_id FK
        datetime issuance_date
        datetime expected_return
        datetime actual_return
        string status
    }

    CONDITION_HISTORY {
        int id PK
        int equipment_id FK
        string condition
        text remarks
        int recorded_by_id FK
        datetime recorded_at
    }

    NOTIFICATION {
        int id PK
        int recipient_id FK
        string title
        text message
        boolean is_read
        datetime created_at
    }

    AUDIT_LOG {
        int id PK
        int user_id FK
        string action
        string module
        string record_id
        text description
        datetime timestamp
    }
```

---

## 3. Data Dictionary

### `Department`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique department identifier. |
| `name` | CharField(120) | Required | Name of the university department. |

### `Location`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique location identifier. |
| `name` | CharField(120) | Required | Room, lab, or storage location name. |
| `department` | ForeignKey(`Department`) | Nullable, `ON DELETE PROTECT` | Owning department. |

### `UserProfile`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique profile identifier. |
| `user` | OneToOneField(`auth.User`) | Unique, `ON DELETE CASCADE` | Linked Django user account. |
| `role` | CharField(20) | Choices: `administrator`, `custodian`, `borrower`; Default: `borrower` | System access role. |
| `department` | ForeignKey(`Department`) | Nullable, `ON DELETE SET NULL` | User's assigned department. |

### `Equipment`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique equipment identifier. |
| `asset_code` | CharField(30) | Unique, Required | Unique asset tag / QR identifier. |
| `name` | CharField(180) | Required | Equipment name. |
| `category` | CharField(80) | Required | Equipment category (e.g., Laboratory, Audio Visual). |
| `serial_number` | CharField(120) | Optional | Manufacturer serial number. |
| `item_type` | CharField(80) | Optional | Sub-type classification. |
| `is_active` | BooleanField | Default: `True` | Soft-delete / active flag. |
| `qr_code` | ImageField | Upload to `equipment_qr/`, Nullable | Generated QR code PNG image. |
| `location` | ForeignKey(`Location`) | Nullable, `ON DELETE PROTECT` | Current storage/lab location. |
| `department` | ForeignKey(`Department`) | Nullable, `ON DELETE PROTECT` | Owning department. |
| `custodian` | ForeignKey(`auth.User`) | Nullable, `ON DELETE SET NULL` | Assigned custodian user. |
| `condition` | CharField(20) | Choices: `excellent`, `good`, `fair`, `damaged`, `maintenance`; Default: `good` | Physical condition. |
| `status` | CharField(20) | Choices: `available`, `reserved`, `borrowed`, `maintenance`, `inactive`; Default: `available` | Operational availability status. |
| `manufacturer` | CharField(120) | Optional | Equipment manufacturer. |
| `model` | CharField(120) | Optional | Equipment model. |
| `description` | TextField | Optional | Additional specifications or notes. |
| `created_at` | DateTimeField | Auto on create | Record creation timestamp. |

### `Reservation`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique reservation identifier. |
| `borrower` | ForeignKey(`auth.User`) | `ON DELETE CASCADE` | User requesting the equipment. |
| `equipment` | ForeignKey(`Equipment`) | `ON DELETE PROTECT` | Requested equipment item. |
| `requested_at` | DateTimeField | Auto on create | Timestamp when request was submitted. |
| `start_date` | DateField | Required | Requested borrowing start date. |
| `expected_return` | DateField | Required | Expected return date. |
| `purpose` | TextField | Required | Reason / class / event for borrowing. |
| `status` | CharField(20) | Choices: `pending`, `approved`, `rejected`, `cancelled`, `completed`; Default: `pending` | Reservation workflow status. |
| `review_notes` | TextField | Optional | Custodian/admin approval or rejection notes. |

### `BorrowingTransaction`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique transaction identifier. |
| `reservation` | ForeignKey(`Reservation`) | Nullable (`None` for walk-ins), `ON DELETE PROTECT` | Linked reservation, if any. |
| `borrower` | ForeignKey(`auth.User`) | `ON DELETE CASCADE` | Borrower receiving the equipment. |
| `equipment` | ForeignKey(`Equipment`) | `ON DELETE PROTECT` | Issued equipment item. |
| `issuance_date` | DateTimeField | Required | Date and time equipment was issued. |
| `expected_return` | DateTimeField | Required | Due date and time for return. |
| `actual_return` | DateTimeField | Nullable | Timestamp when equipment was returned. |
| `status` | CharField(20) | Choices: `approved`, `issued`, `returned`, `overdue`, `cancelled`; Default: `issued` | Loan lifecycle status. |

### `ConditionHistory`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique condition log identifier. |
| `equipment` | ForeignKey(`Equipment`) | `ON DELETE CASCADE` | Inspected equipment item. |
| `condition` | CharField(20) | Required | Recorded condition (`excellent`, `good`, `fair`, `damaged`, `maintenance`). |
| `remarks` | TextField | Optional | Inspection notes. |
| `recorded_by` | ForeignKey(`auth.User`) | Nullable, `ON DELETE SET NULL` | Custodian/admin who recorded the check. |
| `recorded_at` | DateTimeField | Auto on create | Timestamp of inspection. |

### `Notification`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique notification identifier. |
| `recipient` | ForeignKey(`auth.User`) | `ON DELETE CASCADE` | Target user. |
| `title` | CharField(160) | Required | Notification title. |
| `message` | TextField | Required | Notification body. |
| `is_read` | BooleanField | Default: `False` | Read/unread status. |
| `created_at` | DateTimeField | Auto on create | Timestamp of notification. |

### `AuditLog`
| Field | Type | Constraints / Default | Description |
| :--- | :--- | :--- | :--- |
| `id` | Integer | Primary Key, Auto | Unique audit entry identifier. |
| `user` | ForeignKey(`auth.User`) | Nullable, `ON DELETE SET NULL` | User who performed the action. |
| `action` | CharField(120) | Required | Action summary (e.g., `Equipment issued`). |
| `module` | CharField(80) | Required | System module (e.g., `Inventory`, `Issuance`, `Returns`). |
| `record_id` | CharField(60) | Optional | Primary key of the affected record. |
| `description` | TextField | Optional | Additional context. |
| `timestamp` | DateTimeField | Auto on create | Timestamp of the action. |
