# Deploying UniEquip to Vercel & Updating API Endpoints

This guide explains how to deploy the **Django Web & REST API** backend to **Vercel** and what to update in the **Flutter Mobile App** to point to your Vercel-hosted API.

---

## 1. Prerequisites

1. A **Vercel** account ([vercel.com](https://vercel.com)) and GitHub/GitLab/Bitbucket repository.
2. A **cloud PostgreSQL database** (e.g., **Neon**, **Supabase**, or **Vercel Postgres**), because Vercel serverless functions cannot connect to `127.0.0.1`.
3. A `requirements.txt` file in the project root containing your Python dependencies (e.g., `django`, `djangorestframework`, `django-filter`, `drf-spectacular`, `psycopg[binary]`, `python-dotenv`, `qrcode`, `Pillow`, `whitenoise`).

---

## 2. Files to Add / Update in Django

### A. Create `vercel.json` in the project root
```json
{
  "version": 2,
  "builds": [
    {
      "src": "University_Equipment_Inventory_Reservation_and_Borrowing_Management_System/wsgi.py",
      "use": "@vercel/python",
      "config": { "maxLambdaSize": "15mb", "runtime": "python3.12" }
    }
  ],
  "routes": [
    {
      "src": "/(.*)",
      "dest": "University_Equipment_Inventory_Reservation_and_Borrowing_Management_System/wsgi.py"
    }
  ]
}
```

### B. Update `wsgi.py`
Ensure `app = application` is exposed in `University_Equipment_Inventory_Reservation_and_Borrowing_Management_System/wsgi.py` (Vercel's Python runtime looks for `app`):
```python
application = get_wsgi_application()
app = application
```

### C. Update `settings.py`
In `University_Equipment_Inventory_Reservation_and_Borrowing_Management_System/settings.py`:

1. **Allow Vercel domains:**
   ```python
   ALLOWED_HOSTS = [
       'localhost',
       '127.0.0.1',
       '.vercel.app',
   ]

   CSRF_TRUSTED_ORIGINS = [
       'https://*.vercel.app',
   ]
   ```
2. **Static files (CSS/JS):**
   Add `whitenoise.middleware.WhiteNoiseMiddleware` right after `SecurityMiddleware` in `MIDDLEWARE`, and set:
   ```python
   STATIC_ROOT = BASE_DIR / 'staticfiles'
   ```
   Then run `python manage.py collectstatic` before deploying (or in your build command).

---

## 3. Configure Environment Variables in Vercel

In your Vercel Project → **Settings → Environment Variables**, add:

| Variable | Example Value |
| :--- | :--- |
| `POSTGRES_DB` | `neondb` (from your cloud Postgres) |
| `POSTGRES_USER` | `your_db_user` |
| `POSTGRES_PASSWORD` | `your_db_password` |
| `POSTGRES_HOST` | `ep-xxxx.us-east-2.aws.neon.tech` |
| `POSTGRES_PORT` | `5432` |
| `EMAIL_HOST` | `smtp.gmail.com` |
| `EMAIL_PORT` | `587` |
| `EMAIL_USE_TLS` | `True` |
| `EMAIL_HOST_USER` | `your_email@gmail.com` |
| `EMAIL_HOST_PASSWORD` | `your_16_char_app_password` |
| `DEFAULT_FROM_EMAIL` | `UniEquip <your_email@gmail.com>` |

Run migrations against your cloud database once from your local machine:
```bash
python manage.py migrate
```

---

## 4. What to Edit in Flutter Mobile App (API Endpoints)

Once Vercel gives you a production URL (e.g., `https://uniequip-app.vercel.app`), update the mobile app's API base URL:

### Option A: Update `defaultBaseUrl` in `flutter_app/lib/api_client.dart`
Open `flutter_app/lib/api_client.dart` and replace `defaultBaseUrl`:

```dart
class ApiClient {
  static const defaultBaseUrl = 'https://uniequip-app.vercel.app/api';
```

### Option B: Pass it at build time without editing code
```bash
cd flutter_app
flutter build apk --release --dart-define=API_BASE_URL=https://uniequip-app.vercel.app/api
```

### Notes on API Endpoints
- **No endpoint paths need to change**—all routes (`/api/auth/login/`, `/api/auth/register/`, `/api/auth/forgot-password/send/`, `/api/equipment/`, `/api/reservations/`, `/api/transactions/`, `/api/notifications/`, `/api/reports/summary/`) remain identical.
- Make sure your `defaultBaseUrl` uses **`https://`** and ends with **`/api`** (no trailing slash).
- Rebuild the APK (`flutter build apk --release`) after updating `defaultBaseUrl` so users downloading the APK connect to Vercel.
