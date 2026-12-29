# VR Travels REST API Reference (`/api/v1`)

All JSON endpoints return envelope:
```json
{
  "success": true,
  "message": "OK",
  "data": {}
}
```

## Public Admission Form Website (No Login Required)
- `GET /admission-form` (alias `/apply`) — Responsive VR Travels Student Bus Admission Form website.
- `GET /api/v1/public/admission-form/options` — Live pickup stops, active trips, and agency details.
- `POST /api/v1/public/admission-form` — Submit admission application directly into `admission_applications` (`status = 'PENDING'`, `source = 'WEB_FORM'`) and notify Admins:
  ```json
  {
    "pickup_stop_raw": "G. SHAVAN CHOKDI",
    "full_name": "Rahul Patel",
    "trip_choice": "1",
    "address": "12, Main Road",
    "phone_number": "9876543210",
    "father_mobile_no": "9876501234",
    "department": "CE"
  }
  ```

## Authentication
- `POST /api/v1/auth/login` — `{ "phone": "9999999999", "password": "...", "device_id": "..." }`
- `POST /api/v1/auth/refresh`, `/auth/logout`, `/auth/change-password`
- `POST /api/v1/auth/fcm-token` / `DELETE /api/v1/auth/fcm-token`

## Admin Endpoints (`Bearer` + role `ADMIN`)
- Dashboard: `GET /admin/dashboard`
- Admissions: `GET /admin/admissions?status=PENDING&q=`, `GET /admin/admissions/form-link`, `GET /admin/admissions/{id}`, `PATCH /admin/admissions/{id}`, `POST /admin/admissions/{id}/approve`, `POST /admin/admissions/{id}/reject`, `POST /admin/admissions/manual`
- Fleet/Routes/Stops/Trips: `GET /admin/fleet`, `POST /admin/buses`, `PATCH /admin/buses/{id}`, `POST /admin/routes`, `PATCH /admin/routes/{id}`, `DELETE /admin/routes/{id}`, `GET /admin/routes/{id}/available-stops`, `POST /admin/routes/{id}/stops`, `POST /admin/routes/{id}/stops/bulk`, `PATCH /admin/stops/{id}`, `DELETE /admin/stops/{id}`, `POST /admin/trips`, `PATCH /admin/trips/{id}`, `PUT /admin/trips/{id}/stop-times`, `PUT /admin/students/{id}/assignment`
- Approved Students: `GET /admin/students`, `PATCH /admin/students/{id}`, `POST /admin/students/{id}/reset-password`
- Fees & Receipts: `POST /admin/fees/dues/generate`, `GET /admin/fees/payments`, `POST /admin/fees/payments` (supports `billing_months[]`, `amount_mode`, `Idempotency-Key`), `POST /admin/fees/payments/{id}/void`, `POST /admin/fees/adjustments`, `GET /admin/fees/students/{id}`, `GET /admin/fees/receipts/{paymentId}/pdf`
- Expenses: `GET /admin/expense-categories`, `POST /admin/expense-categories`, `GET /admin/expenses`, `POST /admin/expenses`, `POST /admin/expenses/{id}/void`, `POST /admin/expenses/{id}/attachment`
- Accounting: `GET /admin/accounting/summary`, `GET /admin/accounting/ledger`, `GET /admin/accounting/charts?year=2026`, `GET /admin/accounting/export`
- Reminders: `GET /admin/reminders/students?billing_month=2026-12&status=UNPAID`, `POST /admin/reminders/send`, `GET /admin/reminders/history`
- Announcements: `GET /admin/announcements`, `POST /admin/announcements` (broadcast push + in-app notification to all approved students)

## Student Endpoints (`Bearer` + `APPROVED` student only)
- `GET /student/profile`, `POST /student/profile/photo`, `GET /student/route`, `GET /student/fees`, `GET /student/receipts/{paymentId}/pdf`

## Shared Endpoints (`Bearer`)
- `GET /notifications`, `GET /notifications/unread-count`, `POST /notifications/{id}/read`, `POST /notifications/read-all`
- `GET /files/{type}/{id}`
