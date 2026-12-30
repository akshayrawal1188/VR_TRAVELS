-- =============================================================================
-- VR Travels — Migration 005: Other Income (Extra / Private Trips)
-- Safe to run multiple times (idempotent).
-- =============================================================================

CREATE TABLE IF NOT EXISTS other_income (
    id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    idempotency_key VARCHAR(100) NULL,
    trip_description VARCHAR(255) NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    income_date DATE NOT NULL,
    billing_month DATE NOT NULL,
    payment_mode ENUM('CASH', 'UPI', 'BANK_TRANSFER', 'CHEQUE') NOT NULL DEFAULT 'CASH',
    vehicle_number VARCHAR(50) NULL,
    trip_kms DECIMAL(8,2) NULL,
    driver_name VARCHAR(120) NULL,
    party_name VARCHAR(150) NULL,
    reference_no VARCHAR(100) NULL,
    notes TEXT NULL,
    status ENUM('POSTED', 'VOIDED') NOT NULL DEFAULT 'POSTED',
    void_reason TEXT NULL,
    voided_by BIGINT UNSIGNED NULL,
    voided_at DATETIME NULL,
    recorded_by BIGINT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    UNIQUE KEY uq_other_income_idempotency (idempotency_key),
    KEY idx_other_income_date_status (income_date, status),
    KEY idx_other_income_month (billing_month, status),
    CONSTRAINT fk_oi_recorded_by FOREIGN KEY (recorded_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT fk_oi_voided_by FOREIGN KEY (voided_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
