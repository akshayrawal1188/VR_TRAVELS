-- =============================================================================
-- VR Travels — Database Schema (MySQL 8.0+ / MariaDB 10.4+)
-- Includes self-hosted VR Travels Student Admission Form (/admission-form)
-- Charset: utf8mb4 / utf8mb4_unicode_ci (InnoDB)
-- =============================================================================

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- -----------------------------------------------------------------------------
-- 1. USERS (Auth identity; Phone number is primary login ID because Google Form
--    does not collect email)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS users (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    role ENUM('ADMIN', 'STUDENT') NOT NULL,
    phone VARCHAR(20) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    display_name VARCHAR(150) NOT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    must_change_password TINYINT(1) NOT NULL DEFAULT 0,
    last_login_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_users_phone (phone),
    KEY idx_users_role_active (role, is_active)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 2. REFRESH TOKENS (Hashed opaque tokens for JWT rotation & revocation)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS refresh_tokens (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    token_hash CHAR(64) NOT NULL,
    device_id VARCHAR(120) NULL,
    expires_at DATETIME NOT NULL,
    revoked_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_refresh_token_hash (token_hash),
    KEY idx_refresh_user (user_id, revoked_at),
    CONSTRAINT fk_refresh_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 3. USER FCM TOKENS (Multi-device Firebase Cloud Messaging tokens)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS user_fcm_tokens (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    fcm_token VARCHAR(255) NOT NULL,
    device_id VARCHAR(120) NULL,
    platform ENUM('ANDROID', 'IOS', 'WEB') NOT NULL DEFAULT 'ANDROID',
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    last_seen_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_fcm_token (fcm_token),
    KEY idx_fcm_user_active (user_id, is_active),
    CONSTRAINT fk_fcm_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 4. BUSES
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS buses (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    bus_code VARCHAR(30) NOT NULL,
    registration_no VARCHAR(40) NOT NULL,
    capacity SMALLINT UNSIGNED NOT NULL DEFAULT 40,
    driver_name VARCHAR(120) NULL,
    driver_phone VARCHAR(20) NULL,
    conductor_name VARCHAR(120) NULL,
    conductor_phone VARCHAR(20) NULL,
    insurance_expiry DATE NULL,
    fc_expiry DATE NULL,
    permit_expiry DATE NULL,
    notes TEXT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_buses_code (bus_code),
    UNIQUE KEY uq_buses_reg (registration_no)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 5. ROUTES
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS routes (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    route_code VARCHAR(30) NOT NULL,
    route_name VARCHAR(150) NOT NULL,
    start_point VARCHAR(150) NULL,
    end_point VARCHAR(150) NULL,
    distance_km DECIMAL(6,2) NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_routes_code (route_code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 6. ROUTE STOPS (Seeded with exact 19 Google Form stops: A. RAGINI .. S. AAMRAPALI)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS route_stops (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    route_id INT UNSIGNED NOT NULL,
    stop_code VARCHAR(10) NOT NULL,
    form_option_label VARCHAR(150) NOT NULL,
    display_name VARCHAR(150) NOT NULL,
    stop_order SMALLINT UNSIGNED NOT NULL,
    default_monthly_fee DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    latitude DECIMAL(10,7) NULL,
    longitude DECIMAL(10,7) NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_route_stop_code (route_id, stop_code),
    UNIQUE KEY uq_route_stop_form_label (route_id, form_option_label),
    KEY idx_route_stops_order (route_id, stop_order),
    CONSTRAINT fk_route_stops_route FOREIGN KEY (route_id) REFERENCES routes (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 7. TRIPS (Seeded with Trip '1' and Trip '2' matching Google Form TRIP options)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS trips (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    route_id INT UNSIGNED NOT NULL,
    bus_id INT UNSIGNED NULL,
    trip_number VARCHAR(20) NOT NULL,
    trip_name VARCHAR(100) NOT NULL,
    direction ENUM('MORNING_PICKUP', 'EVENING_DROP', 'BOTH') NOT NULL DEFAULT 'BOTH',
    departure_time TIME NULL,
    arrival_time TIME NULL,
    capacity_override SMALLINT UNSIGNED NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_route_trip_number (route_id, trip_number),
    KEY idx_trips_bus (bus_id),
    CONSTRAINT fk_trips_route FOREIGN KEY (route_id) REFERENCES routes (id) ON DELETE CASCADE,
    CONSTRAINT fk_trips_bus FOREIGN KEY (bus_id) REFERENCES buses (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 8. TRIP STOP TIMES (Distinct ETAs per stop on Trip 1 vs Trip 2)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS trip_stop_times (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    trip_id INT UNSIGNED NOT NULL,
    route_stop_id INT UNSIGNED NOT NULL,
    pickup_eta_time TIME NULL,
    drop_eta_time TIME NULL,
    UNIQUE KEY uq_trip_stop (trip_id, route_stop_id),
    CONSTRAINT fk_tst_trip FOREIGN KEY (trip_id) REFERENCES trips (id) ON DELETE CASCADE,
    CONSTRAINT fk_tst_stop FOREIGN KEY (route_stop_id) REFERENCES route_stops (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 9. ADMISSION APPLICATIONS (Exact 7 fields from VR Travels Admission Form)
--    Pending/Rejected rows live ONLY here — never in students/fees/trips!
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS admission_applications (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    submission_uid VARCHAR(191) NOT NULL,
    source ENUM('WEB_FORM', 'MANUAL') NOT NULL DEFAULT 'WEB_FORM',
    submitted_at DATETIME NOT NULL,

    -- Exact 7 Admission Form Fields
    pickup_stop_raw VARCHAR(150) NOT NULL,
    matched_stop_id INT UNSIGNED NULL,
    full_name VARCHAR(150) NOT NULL,
    trip_choice VARCHAR(20) NOT NULL,
    matched_trip_id INT UNSIGNED NULL,
    address TEXT NOT NULL,
    phone_number VARCHAR(30) NOT NULL,
    phone_normalized VARCHAR(20) NULL,
    father_mobile_no VARCHAR(30) NOT NULL,
    father_mobile_normalized VARCHAR(20) NULL,
    department VARCHAR(120) NOT NULL,

    -- Raw payload & validation warnings (never drop real submissions!)
    raw_payload JSON NOT NULL,
    validation_warnings_json JSON NULL,

    -- Admin review workflow
    status ENUM('PENDING', 'APPROVED', 'REJECTED') NOT NULL DEFAULT 'PENDING',
    rejection_reason TEXT NULL,
    admin_notes TEXT NULL,
    reviewed_by BIGINT UNSIGNED NULL,
    reviewed_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    UNIQUE KEY uq_app_google_response (submission_uid),
    KEY idx_app_status_submitted (status, submitted_at),
    KEY idx_app_phone_norm (phone_normalized),
    CONSTRAINT fk_app_matched_stop FOREIGN KEY (matched_stop_id) REFERENCES route_stops (id) ON DELETE SET NULL,
    CONSTRAINT fk_app_matched_trip FOREIGN KEY (matched_trip_id) REFERENCES trips (id) ON DELETE SET NULL,
    CONSTRAINT fk_app_reviewed_by FOREIGN KEY (reviewed_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 10. STUDENTS (Operational roster — created ONLY when Admin approves admission!)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS students (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    application_id BIGINT UNSIGNED NOT NULL,
    student_code VARCHAR(30) NOT NULL,

    -- Core fields aligned 1:1 with Google Form
    full_name VARCHAR(150) NOT NULL,
    department VARCHAR(120) NOT NULL,
    address TEXT NOT NULL,
    phone_number VARCHAR(20) NOT NULL,
    father_mobile_no VARCHAR(20) NOT NULL,

    -- Optional enrichment (not on Google Form)
    photo_path VARCHAR(255) NULL,

    -- Approval & Billing lifecycle
    admission_status ENUM('APPROVED', 'SUSPENDED', 'LEFT') NOT NULL DEFAULT 'APPROVED',
    join_date DATE NOT NULL,
    assigned_monthly_fee DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    default_concession DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    approved_by BIGINT UNSIGNED NULL,
    approved_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    UNIQUE KEY uq_students_user (user_id),
    UNIQUE KEY uq_students_application (application_id),
    UNIQUE KEY uq_students_code (student_code),
    UNIQUE KEY uq_students_phone (phone_number),
    KEY idx_students_status (admission_status),
    KEY idx_students_dept (department),
    CONSTRAINT fk_students_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE RESTRICT,
    CONSTRAINT fk_students_application FOREIGN KEY (application_id) REFERENCES admission_applications (id) ON DELETE RESTRICT,
    CONSTRAINT fk_students_approved_by FOREIGN KEY (approved_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 11. STUDENT TRIP ASSIGNMENTS (Approved students only)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS student_trip_assignments (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    student_id BIGINT UNSIGNED NOT NULL,
    trip_id INT UNSIGNED NOT NULL,
    route_stop_id INT UNSIGNED NOT NULL,
    trip_slot ENUM('BOTH', 'MORNING', 'EVENING') NOT NULL DEFAULT 'BOTH',
    effective_from DATE NOT NULL,
    effective_to DATE NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    assigned_by BIGINT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    KEY idx_sta_trip_active (trip_id, is_active),
    KEY idx_sta_student_active (student_id, is_active),
    KEY idx_sta_stop_active (route_stop_id, is_active),
    CONSTRAINT fk_sta_student FOREIGN KEY (student_id) REFERENCES students (id) ON DELETE CASCADE,
    CONSTRAINT fk_sta_trip FOREIGN KEY (trip_id) REFERENCES trips (id) ON DELETE RESTRICT,
    CONSTRAINT fk_sta_stop FOREIGN KEY (route_stop_id) REFERENCES route_stops (id) ON DELETE RESTRICT,
    CONSTRAINT fk_sta_assigned_by FOREIGN KEY (assigned_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 12. FEE DUES (Monthly expected dues per approved student)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS fee_dues (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    student_id BIGINT UNSIGNED NOT NULL,
    billing_month DATE NOT NULL,
    base_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    additions_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    deductions_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    paid_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    due_date DATE NOT NULL,
    status ENUM('UNPAID', 'PARTIAL', 'PAID', 'WAIVED') NOT NULL DEFAULT 'UNPAID',
    notes TEXT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_fee_due_student_month (student_id, billing_month),
    KEY idx_fee_dues_month_status (billing_month, status),
    KEY idx_fee_dues_status_due_date (status, due_date),
    CONSTRAINT fk_fee_dues_student FOREIGN KEY (student_id) REFERENCES students (id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 13. FEE PAYMENTS (Immutable financial entries; void instead of delete)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS fee_payments (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    receipt_no VARCHAR(40) NOT NULL,
    student_id BIGINT UNSIGNED NOT NULL,
    fee_due_id BIGINT UNSIGNED NULL,
    idempotency_key VARCHAR(100) NULL,
    entry_kind ENUM('PAYMENT', 'REFUND') NOT NULL DEFAULT 'PAYMENT',
    amount DECIMAL(10,2) NOT NULL,
    payment_date DATE NOT NULL,
    payment_mode ENUM('CASH', 'UPI', 'BANK_TRANSFER', 'CHEQUE') NOT NULL DEFAULT 'CASH',
    reference_no VARCHAR(100) NULL,
    remarks TEXT NULL,
    status ENUM('POSTED', 'VOIDED') NOT NULL DEFAULT 'POSTED',
    void_reason TEXT NULL,
    voided_by BIGINT UNSIGNED NULL,
    voided_at DATETIME NULL,
    collected_by BIGINT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_fee_payments_receipt (receipt_no),
    UNIQUE KEY uq_fee_payments_idempotency (idempotency_key),
    KEY idx_fee_payments_date_status (payment_date, status),
    KEY idx_fee_payments_student_date (student_id, payment_date),
    CONSTRAINT fk_fp_student FOREIGN KEY (student_id) REFERENCES students (id) ON DELETE RESTRICT,
    CONSTRAINT fk_fp_due FOREIGN KEY (fee_due_id) REFERENCES fee_dues (id) ON DELETE SET NULL,
    CONSTRAINT fk_fp_collected_by FOREIGN KEY (collected_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT fk_fp_voided_by FOREIGN KEY (voided_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 14. FEE ADJUSTMENTS (Explicit additions/fines & deductions/concessions)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS fee_adjustments (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    student_id BIGINT UNSIGNED NOT NULL,
    fee_due_id BIGINT UNSIGNED NULL,
    adjustment_type ENUM(
        'ADDITION_FINE',
        'ADDITION_OTHER',
        'DEDUCTION_CONCESSION',
        'DEDUCTION_DISCOUNT',
        'DEDUCTION_WAIVER'
    ) NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    reason VARCHAR(255) NOT NULL,
    effective_date DATE NOT NULL,
    status ENUM('POSTED', 'VOIDED') NOT NULL DEFAULT 'POSTED',
    void_reason TEXT NULL,
    voided_by BIGINT UNSIGNED NULL,
    voided_at DATETIME NULL,
    created_by BIGINT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY idx_fa_student_date (student_id, effective_date),
    KEY idx_fa_due (fee_due_id),
    CONSTRAINT fk_fa_student FOREIGN KEY (student_id) REFERENCES students (id) ON DELETE RESTRICT,
    CONSTRAINT fk_fa_due FOREIGN KEY (fee_due_id) REFERENCES fee_dues (id) ON DELETE SET NULL,
    CONSTRAINT fk_fa_created_by FOREIGN KEY (created_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT fk_fa_voided_by FOREIGN KEY (voided_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 15. RECEIPT SEQUENCES (Atomic gap-free sequential numbering per FY)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS receipt_sequences (
    financial_year VARCHAR(10) NOT NULL PRIMARY KEY,
    last_seq INT UNSIGNED NOT NULL DEFAULT 0,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 16. EXPENSE CATEGORIES
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS expense_categories (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    code VARCHAR(40) NOT NULL,
    name VARCHAR(100) NOT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_exp_cat_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 17. EXPENSES (Monthly/daily operational expenditures; void instead of delete)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS expenses (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    category_id INT UNSIGNED NOT NULL,
    bus_id INT UNSIGNED NULL,
    idempotency_key VARCHAR(100) NULL,
    title VARCHAR(180) NOT NULL,
    vendor_name VARCHAR(150) NULL,
    amount DECIMAL(10,2) NOT NULL,
    expense_date DATE NOT NULL,
    billing_month DATE NOT NULL,
    payment_mode ENUM('CASH', 'UPI', 'BANK_TRANSFER', 'CHEQUE') NOT NULL DEFAULT 'CASH',
    reference_no VARCHAR(100) NULL,
    bill_attachment_path VARCHAR(255) NULL,
    notes TEXT NULL,
    status ENUM('POSTED', 'VOIDED') NOT NULL DEFAULT 'POSTED',
    void_reason TEXT NULL,
    voided_by BIGINT UNSIGNED NULL,
    voided_at DATETIME NULL,
    recorded_by BIGINT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_expenses_idempotency (idempotency_key),
    KEY idx_expenses_date_status (expense_date, status),
    KEY idx_expenses_month_cat (billing_month, category_id),
    KEY idx_expenses_bus (bus_id),
    CONSTRAINT fk_exp_category FOREIGN KEY (category_id) REFERENCES expense_categories (id) ON DELETE RESTRICT,
    CONSTRAINT fk_exp_bus FOREIGN KEY (bus_id) REFERENCES buses (id) ON DELETE SET NULL,
    CONSTRAINT fk_exp_recorded_by FOREIGN KEY (recorded_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT fk_exp_voided_by FOREIGN KEY (voided_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 18. REMINDER LOGS (Tracks single/bulk fee reminder batches)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS reminder_logs (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    batch_uuid CHAR(36) NOT NULL,
    sent_by BIGINT UNSIGNED NULL,
    billing_month DATE NULL,
    filter_criteria_json JSON NULL,
    title VARCHAR(180) NOT NULL,
    message_template TEXT NOT NULL,
    total_targeted INT UNSIGNED NOT NULL DEFAULT 0,
    total_push_sent INT UNSIGNED NOT NULL DEFAULT 0,
    total_failed INT UNSIGNED NOT NULL DEFAULT 0,
    total_no_token INT UNSIGNED NOT NULL DEFAULT 0,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_reminder_batch (batch_uuid),
    CONSTRAINT fk_reminder_sent_by FOREIGN KEY (sent_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 19. NOTIFICATIONS (In-app notification inbox + push delivery status)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS notifications (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    user_id BIGINT UNSIGNED NOT NULL,
    reminder_log_id BIGINT UNSIGNED NULL,
    type ENUM(
        'ADMISSION_NEW',
        'ADMISSION_APPROVED',
        'FEE_REMINDER',
        'PAYMENT_RECEIVED',
        'ROUTE_CHANGED',
        'ANNOUNCEMENT'
    ) NOT NULL,
    title VARCHAR(180) NOT NULL,
    body TEXT NOT NULL,
    data_json JSON NULL,
    is_read TINYINT(1) NOT NULL DEFAULT 0,
    read_at DATETIME NULL,
    push_status ENUM('PENDING', 'SENT', 'FAILED', 'SKIPPED') NOT NULL DEFAULT 'PENDING',
    push_error VARCHAR(255) NULL,
    created_by BIGINT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY idx_notif_user_read_created (user_id, is_read, created_at),
    KEY idx_notif_reminder (reminder_log_id),
    CONSTRAINT fk_notif_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT fk_notif_reminder FOREIGN KEY (reminder_log_id) REFERENCES reminder_logs (id) ON DELETE SET NULL,
    CONSTRAINT fk_notif_created_by FOREIGN KEY (created_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 20. NOTIFICATION JOBS (Queue for scalable bulk FCM HTTP v1 delivery)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS notification_jobs (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    notification_id BIGINT UNSIGNED NOT NULL,
    status ENUM('PENDING', 'PROCESSING', 'DONE', 'FAILED') NOT NULL DEFAULT 'PENDING',
    attempts TINYINT UNSIGNED NOT NULL DEFAULT 0,
    next_run_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    last_error VARCHAR(255) NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    KEY idx_njob_status_next (status, next_run_at),
    CONSTRAINT fk_njob_notification FOREIGN KEY (notification_id) REFERENCES notifications (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- 21. AUDIT LOGS & APP SETTINGS
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS audit_logs (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    actor_user_id BIGINT UNSIGNED NULL,
    action VARCHAR(80) NOT NULL,
    entity_type VARCHAR(60) NOT NULL,
    entity_id VARCHAR(60) NOT NULL,
    old_values_json JSON NULL,
    new_values_json JSON NULL,
    ip_address VARCHAR(45) NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY idx_audit_entity (entity_type, entity_id),
    KEY idx_audit_created (created_at),
    CONSTRAINT fk_audit_actor FOREIGN KEY (actor_user_id) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS announcements (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(180) NOT NULL,
    message TEXT NOT NULL,
    total_targeted INT UNSIGNED NOT NULL DEFAULT 0,
    total_push_sent INT UNSIGNED NOT NULL DEFAULT 0,
    total_failed INT UNSIGNED NOT NULL DEFAULT 0,
    total_no_token INT UNSIGNED NOT NULL DEFAULT 0,
    sent_by BIGINT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    KEY idx_announcements_created (created_at),
    CONSTRAINT fk_announcements_sent_by FOREIGN KEY (sent_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS app_settings (
    setting_key VARCHAR(80) NOT NULL PRIMARY KEY,
    setting_value TEXT NULL,
    updated_by BIGINT UNSIGNED NULL,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_settings_updated_by FOREIGN KEY (updated_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET FOREIGN_KEY_CHECKS = 1;
