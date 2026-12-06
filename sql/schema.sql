-- ПР № 1. Восемь предметных таблиц и журнал аудита.
BEGIN;

CREATE SCHEMA IF NOT EXISTS lending_analysis;

-- При повторном запуске таблицы и их данные удаляются.
-- Сначала удаляем представления, которые используют таблицы.
DROP VIEW IF EXISTS lending_analysis.v_corporate_risk_summary;
DROP MATERIALIZED VIEW IF EXISTS lending_analysis.mv_borrower_risk;
DROP VIEW IF EXISTS lending_analysis.v_retail_summary;

-- Сначала удаляем таблицы со ссылками, затем таблицы, на которые они ссылаются.
DROP TABLE IF EXISTS lending_analysis.audit_log;
DROP TABLE IF EXISTS lending_analysis.collateral;
DROP TABLE IF EXISTS lending_analysis.loan_contracts;
DROP TABLE IF EXISTS lending_analysis.borrower_financials;
DROP TABLE IF EXISTS lending_analysis.borrowers;
DROP TABLE IF EXISTS lending_analysis.issued_loans;
DROP TABLE IF EXISTS lending_analysis.credit_assessments;
DROP TABLE IF EXISTS lending_analysis.loan_applications;
DROP TABLE IF EXISTS lending_analysis.customers;

-- 1. Розничные заявки и выданные кредиты.
CREATE TABLE lending_analysis.customers (
    customer_id text PRIMARY KEY CHECK (customer_id ~ '^CUS-[0-9]{8}$')
);

CREATE TABLE lending_analysis.loan_applications (
    loan_id text PRIMARY KEY CHECK (loan_id ~ '^LN-[0-9]{8}$'),
    customer_id text NOT NULL REFERENCES lending_analysis.customers (customer_id),
    application_date date NOT NULL,
    loan_purpose text NOT NULL CHECK (loan_purpose IN (
        'business', 'debt_consolidation', 'education', 'home_improvement', 'medical', 'personal'
    )),
    loan_status text NOT NULL CHECK (loan_status IN ('approved', 'rejected', 'disbursed')),
    principal_ngn numeric(18, 2) NOT NULL CHECK (principal_ngn > 0 AND principal_ngn <> 'NaN'::numeric),
    interest_rate_annual numeric(20, 18) NOT NULL CHECK (interest_rate_annual BETWEEN 0 AND 1),
    tenor_months smallint NOT NULL CHECK (tenor_months > 0),
    monthly_payment_ngn numeric(18, 2) NOT NULL
        CHECK (monthly_payment_ngn > 0 AND monthly_payment_ngn <> 'NaN'::numeric),
    UNIQUE (loan_id, loan_status)
);

CREATE TABLE lending_analysis.credit_assessments (
    loan_id text PRIMARY KEY REFERENCES lending_analysis.loan_applications (loan_id),
    state text NOT NULL CHECK (btrim(state) <> ''),
    employment_type text NOT NULL CHECK (employment_type IN (
        'government', 'private_sector', 'self_employed', 'unemployed'
    )),
    salary_ngn numeric(18, 2) NOT NULL CHECK (salary_ngn >= 0 AND salary_ngn <> 'NaN'::numeric),
    debt_to_income_ratio numeric(20, 18) NOT NULL
        CHECK (debt_to_income_ratio >= 0 AND debt_to_income_ratio <> 'NaN'::numeric),
    credit_score smallint NOT NULL CHECK (credit_score BETWEEN 300 AND 850),
    salary_detected boolean NOT NULL
);

CREATE TABLE lending_analysis.issued_loans (
    loan_id text PRIMARY KEY,
    disbursement_date date NOT NULL,
    dpd_current smallint NOT NULL CHECK (dpd_current >= 0),
    dpd_max_90d smallint NOT NULL CHECK (dpd_max_90d >= 0),
    default_90d boolean NOT NULL,
    default_180d boolean NOT NULL,
    -- Составной FK связывает выдачу только с заявкой в статусе disbursed.
    loan_status text GENERATED ALWAYS AS ('disbursed'::text) STORED NOT NULL,
    FOREIGN KEY (loan_id, loan_status)
        REFERENCES lending_analysis.loan_applications (loan_id, loan_status)
);

-- 2. Учебные корпоративные кредиты.
CREATE TABLE lending_analysis.borrowers (
    borrower_id text PRIMARY KEY CHECK (borrower_id ~ '^ORG-[0-9]{6}$'),
    industry text NOT NULL CHECK (btrim(industry) <> '')
);

CREATE TABLE lending_analysis.borrower_financials (
    borrower_id text NOT NULL REFERENCES lending_analysis.borrowers (borrower_id),
    fiscal_year integer NOT NULL CHECK (fiscal_year BETWEEN 2000 AND 2100),
    revenue_ngn numeric(18, 2) NOT NULL CHECK (revenue_ngn > 0 AND revenue_ngn <> 'NaN'::numeric),
    net_profit_ngn numeric(18, 2) NOT NULL CHECK (net_profit_ngn <> 'NaN'::numeric),
    PRIMARY KEY (borrower_id, fiscal_year)
);

CREATE TABLE lending_analysis.loan_contracts (
    contract_id text PRIMARY KEY CHECK (contract_id ~ '^CTR-[0-9]{6}-[0-9]{2}$'),
    borrower_id text NOT NULL,
    signed_on date NOT NULL,
    principal_ngn numeric(18, 2) NOT NULL CHECK (principal_ngn > 0 AND principal_ngn <> 'NaN'::numeric),
    outstanding_ngn numeric(18, 2) NOT NULL CHECK (outstanding_ngn BETWEEN 0 AND principal_ngn),
    revenue_year integer GENERATED ALWAYS AS (EXTRACT(YEAR FROM signed_on)::integer - 1) STORED NOT NULL,
    FOREIGN KEY (borrower_id, revenue_year)
        REFERENCES lending_analysis.borrower_financials (borrower_id, fiscal_year)
);

CREATE TABLE lending_analysis.collateral (
    contract_id text NOT NULL REFERENCES lending_analysis.loan_contracts (contract_id),
    item_no smallint NOT NULL CHECK (item_no > 0),
    collateral_type text NOT NULL CHECK (collateral_type IN ('equipment', 'vehicle', 'inventory')),
    appraised_value_ngn numeric(18, 2) NOT NULL
        CHECK (appraised_value_ngn > 0 AND appraised_value_ngn <> 'NaN'::numeric),
    PRIMARY KEY (contract_id, item_no)
);

-- 3. Журнал для проекта доступа и регистрации первичного импорта.
CREATE TABLE lending_analysis.audit_log (
    audit_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    changed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    login_name name NOT NULL DEFAULT session_user,
    acting_role name NOT NULL DEFAULT current_user,
    table_name text NOT NULL,
    operation text NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE', 'IMPORT')),
    old_row jsonb,
    new_row jsonb,
    CHECK (
        (operation IN ('INSERT', 'IMPORT') AND old_row IS NULL AND new_row IS NOT NULL)
        OR (operation = 'UPDATE' AND old_row IS NOT NULL AND new_row IS NOT NULL)
        OR (operation = 'DELETE' AND old_row IS NOT NULL AND new_row IS NULL)
    )
);

-- 4. Индексы по истории клиента, дате выдачи, просрочке и данным компаний.
CREATE INDEX idx_applications_customer_date
    ON lending_analysis.loan_applications (customer_id, application_date DESC, loan_id);

CREATE INDEX idx_issued_loans_date
    ON lending_analysis.issued_loans (disbursement_date);

CREATE INDEX idx_issued_loans_overdue
    ON lending_analysis.issued_loans (dpd_current DESC, loan_id)
    WHERE dpd_current > 0;

CREATE INDEX idx_financials_year_profit
    ON lending_analysis.borrower_financials (fiscal_year, net_profit_ngn DESC, borrower_id);

CREATE INDEX idx_contracts_open_borrower
    ON lending_analysis.loan_contracts (borrower_id)
    WHERE outstanding_ngn > 0;

COMMIT;
