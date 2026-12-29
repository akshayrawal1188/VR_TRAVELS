-- =============================================================================
-- Migration 002: Replace Google Form intake with Self-Hosted Web Admission Form
-- Safe to run on an existing VR Travels local DB with approved students.
-- =============================================================================

SET NAMES utf8mb4;

-- 1. Rename google_response_id -> submission_uid & migrate source ENUM cleanly
ALTER TABLE admission_applications
    MODIFY COLUMN source ENUM('WEB_FORM', 'MANUAL', 'WEBHOOK', 'SHEET_SYNC') NOT NULL DEFAULT 'WEB_FORM';

UPDATE admission_applications
SET source = 'WEB_FORM'
WHERE source IN ('WEBHOOK', 'SHEET_SYNC');

ALTER TABLE admission_applications
    MODIFY COLUMN source ENUM('WEB_FORM', 'MANUAL') NOT NULL DEFAULT 'WEB_FORM';

-- Rename column google_response_id -> submission_uid (preserving existing rows & unique index)
ALTER TABLE admission_applications
    CHANGE COLUMN google_response_id submission_uid VARCHAR(191) NOT NULL;

-- 2. Clean up old Google Form settings keys
DELETE FROM app_settings WHERE setting_key IN ('google_form_url', 'google_form_id', 'last_form_sync_at');

INSERT IGNORE INTO app_settings (setting_key, setting_value)
VALUES ('admission_form_url', '');
