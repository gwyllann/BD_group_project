-- Запуск через psql. source_dir указывает на папку с loans_data.csv.
\cd :source_dir
BEGIN;

CREATE TEMP TABLE loans_stage (
    loan_id text NOT NULL,
    customer_id text NOT NULL,
    application_date date NOT NULL,
    disbursement_date date,
    loan_status text NOT NULL,
    principal_ngn numeric NOT NULL,
    interest_rate_annual numeric NOT NULL,
    tenor_months smallint NOT NULL,
    monthly_payment_ngn numeric NOT NULL,
    salary_ngn numeric NOT NULL,
    debt_to_income_ratio numeric NOT NULL,
    credit_score smallint NOT NULL,
    employment_type text NOT NULL,
    loan_purpose text NOT NULL,
    state text NOT NULL,
    salary_detected boolean NOT NULL,
    dpd_current smallint NOT NULL,
    dpd_max_90d smallint NOT NULL,
    default_90d boolean NOT NULL,
    default_180d boolean NOT NULL,
    CHECK (
        (loan_status = 'disbursed' AND disbursement_date IS NOT NULL
            AND disbursement_date >= application_date)
        OR
        (loan_status <> 'disbursed' AND disbursement_date IS NULL
            AND dpd_current = 0 AND dpd_max_90d = 0 AND NOT default_90d AND NOT default_180d)
    )
) ON COMMIT DROP;

\copy loans_stage FROM 'loans_data.csv' WITH (FORMAT CSV, HEADER MATCH, ENCODING 'UTF8')

INSERT INTO lending_analysis.customers (customer_id)
SELECT DISTINCT customer_id FROM loans_stage;

INSERT INTO lending_analysis.loan_applications (
    loan_id, customer_id, application_date, loan_purpose, loan_status,
    principal_ngn, interest_rate_annual, tenor_months, monthly_payment_ngn
)
SELECT loan_id, customer_id, application_date, loan_purpose, loan_status,
       principal_ngn, interest_rate_annual, tenor_months, monthly_payment_ngn
FROM loans_stage;

INSERT INTO lending_analysis.credit_assessments (
    loan_id, state, employment_type, salary_ngn, debt_to_income_ratio, credit_score, salary_detected
)
SELECT loan_id, state, employment_type, salary_ngn, debt_to_income_ratio, credit_score, salary_detected
FROM loans_stage;

INSERT INTO lending_analysis.issued_loans (
    loan_id, disbursement_date, dpd_current, dpd_max_90d, default_90d, default_180d
)
SELECT loan_id, disbursement_date, dpd_current, dpd_max_90d, default_90d, default_180d
FROM loans_stage
WHERE loan_status = 'disbursed';

INSERT INTO lending_analysis.audit_log (table_name, operation, new_row)
SELECT 'lending_analysis.loan_applications', 'IMPORT', jsonb_build_object(
    'file', 'loans_data.csv',
    'applications', COUNT(*),
    'issued_loans', COUNT(disbursement_date)
)
FROM loans_stage;

COMMIT;
