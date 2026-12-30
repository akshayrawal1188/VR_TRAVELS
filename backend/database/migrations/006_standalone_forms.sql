-- =============================================================================
-- Migration 006: Standalone Admission Form Options (Decoupled from Fleet)
-- Safe for MySQL 8+ and MariaDB 10.4+.
-- Admission forms now store their own stop/trip dropdown text lists so
-- creating, editing, closing, or deleting a form NEVER alters live routes/trips.
-- =============================================================================

SET NAMES utf8mb4;

ALTER TABLE admission_forms
    ADD COLUMN stop_options_json JSON NULL AFTER trip_ids_json,
    ADD COLUMN trip_options_json JSON NULL AFTER stop_options_json;
