CREATE DATABASE IF NOT EXISTS student_loan_fund
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE student_loan_fund;

DROP TABLE IF EXISTS status_history;
DROP TABLE IF EXISTS installments;
DROP TABLE IF EXISTS guarantors;
DROP TABLE IF EXISTS loan_requests;
DROP TABLE IF EXISTS users;
DROP TABLE IF EXISTS alembic_version;

CREATE TABLE users (
    id INT NOT NULL AUTO_INCREMENT,
    name VARCHAR(150) NOT NULL,
    email VARCHAR(254) NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    role ENUM('applicant', 'officer', 'manager', 'reporter') NOT NULL DEFAULT 'applicant',
    credit_score INT NOT NULL DEFAULT 100,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    UNIQUE KEY uq_users_email (email)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE TABLE loan_requests (
    id INT NOT NULL AUTO_INCREMENT,
    applicant_id INT NOT NULL,
    amount BIGINT NOT NULL,
    purpose TEXT NOT NULL,
    months_count INT NOT NULL,
    status ENUM(
        'SUBMITTED',
        'UNDER_REVIEW',
        'NEEDS_FIX',
        'OFFICER_APPROVED',
        'APPROVED',
        'REJECTED',
        'PAID',
        'AUTO_ESCALATED'
    ) NOT NULL DEFAULT 'SUBMITTED',
    rejection_reason TEXT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY ix_loan_requests_status_created_at_id (status, created_at, id),
    KEY ix_loan_requests_status_updated_at_id (status, updated_at, id),
    KEY ix_loan_requests_created_at_id (created_at, id),
    KEY ix_loan_requests_applicant_id (applicant_id),
    CONSTRAINT ck_loan_requests_amount_positive CHECK (amount > 0),
    CONSTRAINT ck_loan_requests_months_count_range CHECK (months_count BETWEEN 1 AND 60),
    CONSTRAINT ck_loan_requests_purpose_not_empty CHECK (CHAR_LENGTH(TRIM(purpose)) >= 1),
    CONSTRAINT fk_loan_requests_applicant_id_users
        FOREIGN KEY (applicant_id) REFERENCES users (id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE TABLE guarantors (
    id INT NOT NULL AUTO_INCREMENT,
    loan_request_id INT NOT NULL,
    name VARCHAR(150) NOT NULL,
    national_code VARCHAR(20) NOT NULL,
    is_approved TINYINT(1) NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY ix_guarantors_loan_request_id (loan_request_id),
    UNIQUE KEY uq_guarantors_loan_request_national_code (loan_request_id, national_code),
    CONSTRAINT fk_guarantors_loan_request_id_loan_requests
        FOREIGN KEY (loan_request_id) REFERENCES loan_requests (id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE TABLE installments (
    id INT NOT NULL AUTO_INCREMENT,
    loan_request_id INT NOT NULL,
    amount BIGINT NOT NULL,
    due_date DATE NOT NULL,
    is_paid TINYINT(1) NOT NULL DEFAULT 0,
    paid_at DATETIME NULL,
    PRIMARY KEY (id),
    KEY ix_installments_loan_request_id_due_date (loan_request_id, due_date),
    UNIQUE KEY uq_installments_loan_request_due_date (loan_request_id, due_date),
    CONSTRAINT fk_installments_loan_request_id_loan_requests
        FOREIGN KEY (loan_request_id) REFERENCES loan_requests (id) ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE TABLE status_history (
    id INT NOT NULL AUTO_INCREMENT,
    loan_request_id INT NOT NULL,
    changed_by INT NULL,
    old_status ENUM(
        'SUBMITTED',
        'UNDER_REVIEW',
        'NEEDS_FIX',
        'OFFICER_APPROVED',
        'APPROVED',
        'REJECTED',
        'PAID',
        'AUTO_ESCALATED'
    ) NULL,
    new_status ENUM(
        'SUBMITTED',
        'UNDER_REVIEW',
        'NEEDS_FIX',
        'OFFICER_APPROVED',
        'APPROVED',
        'REJECTED',
        'PAID',
        'AUTO_ESCALATED'
    ) NOT NULL,
    note TEXT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY ix_status_history_loan_request_id (loan_request_id),
    KEY ix_status_history_changed_by (changed_by),
    CONSTRAINT fk_status_history_loan_request_id_loan_requests
        FOREIGN KEY (loan_request_id) REFERENCES loan_requests (id) ON DELETE RESTRICT,
    CONSTRAINT fk_status_history_changed_by_users
        FOREIGN KEY (changed_by) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
