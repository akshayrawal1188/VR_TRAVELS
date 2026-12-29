-- =============================================================================
-- Migration 003: Announcements broadcast history (sent to all approved students)
-- =============================================================================

SET NAMES utf8mb4;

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
