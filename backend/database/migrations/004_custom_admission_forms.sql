-- =============================================================================
-- Migration 004: Custom Admission Forms (per-route / per-trip shareable forms)
-- Safe for MySQL 8+ and MariaDB 10.4+.
-- =============================================================================

SET NAMES utf8mb4;

CREATE TABLE IF NOT EXISTS admission_forms (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    slug VARCHAR(64) NOT NULL,
    title VARCHAR(150) NOT NULL,
    subtitle VARCHAR(255) NULL,
    route_id INT UNSIGNED NULL,
    trip_ids_json JSON NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_by BIGINT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_admission_forms_slug (slug),
    KEY idx_af_route (route_id),
    CONSTRAINT fk_af_route FOREIGN KEY (route_id) REFERENCES routes (id) ON DELETE SET NULL,
    CONSTRAINT fk_af_created_by FOREIGN KEY (created_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Seed default combined form so existing /admission-form link keeps working
INSERT IGNORE INTO admission_forms (slug, title, subtitle, route_id, trip_ids_json, is_active)
VALUES (
    'default',
    'STUDENT INFORMATION',
    'Fill out all required details below to apply for college bus service. Once Admin approves your application, you will receive your login credentials.',
    NULL,
    NULL,
    1
);

-- Track which form each application was submitted from
ALTER TABLE admission_applications
    ADD COLUMN form_id INT UNSIGNED NULL AFTER submission_uid,
    ADD KEY idx_app_form_id (form_id),
    ADD CONSTRAINT fk_app_form FOREIGN KEY (form_id) REFERENCES admission_forms (id) ON DELETE SET NULL;
