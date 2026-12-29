# VR Travels — College Bus Management App

Full-stack transportation management system built with **Flutter**, **PHP 8.2+**, **MySQL 8.0+ / MariaDB 10.4+**, **Firebase Cloud Messaging (HTTP v1)**, and a **self-hosted Student Admission Form website** (`/admission-form`).

## Architecture Overview
- **`backend/`** — Plain PHP 8.2 REST API + built-in **Student Admission Form website** (`GET /admission-form`).
  - Students fill out the form in any browser (no login required, exact 7 required fields: `PICK UP (STOP)`, `Name`, `TRIP`, `Address`, `Phone number`, `FATHER MOB. NO.`, `Department`).
  - Submissions appear immediately under **Admin → Admission Forms → PENDING** for **Approve** or **Reject**.
  - Strict **approval gate**: pending/rejected applicants remain in `admission_applications` and never appear in `students`, fee entries, reminders, or trip assignments until approved.
- **`mobile/`** — Flutter 3.47+ app (Admin & Student modules, vertical Trip route timeline, checkbox-only Google-aligned Stop picker, multi-month Fee Entry with locked paid months, Student Profile Card & PDF Receipts, push + in-app notifications).
- **`docs/`** — Nginx config example (`nginx.conf.example`) and API reference (`API.md`).

---

## 1. Database Setup
For a **fresh install**:
```bash
mysql -u root -p -e "CREATE DATABASE IF NOT EXISTS vr_travels CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
mysql -u root -p vr_travels < backend/database/migrations/001_init.sql
mysql -u root -p vr_travels < backend/database/seeds/001_seed.sql
```
*(Existing DB upgrade: run `backend/database/migrations/002_web_admission_form.sql` once.)*

Default seeded Admin login *(change immediately on first login)*:
- **Phone**: `9999999999`
- **Password**: `Admin@1234`

---

## 2. Backend & Admission Form Website Setup
1. Copy `backend/.env.example` → `backend/.env` and configure DB credentials and `JWT_SECRET`.
2. Optional override for the shareable link returned by **Copy the Form Link**:
   - Local Wi-Fi testing: `PUBLIC_FORM_URL=http://192.168.0.106:8080/admission-form`
   - Production: `PUBLIC_FORM_URL=https://api.yourdomain.com/admission-form`
   *(If left blank, the backend automatically builds the URL from the incoming request host.)*
3. Install Composer dependencies (for Dompdf PDF receipts):
   ```bash
   cd backend
   composer install --no-dev --optimize-autoloader
   ```
4. Start locally:
   ```bash
   php -S 0.0.0.0:8080 -t backend/public
   ```
   - API health: `http://localhost:8080/api/v1/health`
   - Public Admission Form Website: `http://localhost:8080/admission-form`
5. Run backend unit tests:
   ```bash
   php backend/tests/test_admission_form.php
   ```

---

## 3. Sharing the Admission Form Link
1. Open the **VR Travels** app as **Admin** → **Admission Forms**.
2. Tap **Copy the Form Link** (or the open-in-browser icon to preview).
3. Share the link on WhatsApp/college groups. Every submission appears immediately in **Admission Forms → PENDING** where Admin can **Approve** (creates student login + temp password + WhatsApp share) or **Reject**.

---

## 4. Firebase Cloud Messaging (HTTP v1) Setup
1. Register Android (`com.vrtravels.vr_travels`) and iOS (`com.vrtravels.app`) in Firebase and place `google-services.json` in `mobile/android/app/` and `GoogleService-Info.plist` in `mobile/ios/Runner/` (or inject via Codemagic's `GOOGLE_SERVICE_INFO_PLIST_BASE64`).
2. Save the Service Account JSON to `backend/storage/secrets/firebase-service-account.json` and set `FIREBASE_PROJECT_ID` in `backend/.env`.

---

## 5. Production Cron Jobs
```cron
* * * * * php /var/www/vr-travels/backend/bin/process_notifications.php >> /var/www/vr-travels/backend/storage/logs/cron_notif.log 2>&1
15 0 1 * * php /var/www/vr-travels/backend/bin/generate_monthly_dues.php >> /var/www/vr-travels/backend/storage/logs/cron_dues.log 2>&1
```

---

## 6. Flutter App (`mobile/`)
```bash
cd mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080/api/v1
```
