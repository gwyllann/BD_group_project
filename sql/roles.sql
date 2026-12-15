-- Групповые роли. Логины участников отдельно получают членство.
BEGIN;

DO $$
DECLARE
    role_name text;
BEGIN
    FOREACH role_name IN ARRAY ARRAY['credit_analyst', 'credit_operator', 'loan_committee', 'admin_dba']
    LOOP
        IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = role_name) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', role_name);
        ELSE
            -- Старые групповые роли больше не принимают прямые подключения.
            EXECUTE format('ALTER ROLE %I NOLOGIN PASSWORD NULL', role_name);
        END IF;
    END LOOP;
END;
$$;

REVOKE ALL ON SCHEMA lending_analysis FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA lending_analysis FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA lending_analysis FROM PUBLIC;
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA lending_analysis FROM PUBLIC;

-- Снимаем старые табличные GRANT из предыдущего варианта проекта.
REVOKE ALL ON ALL TABLES IN SCHEMA lending_analysis
    FROM credit_analyst, credit_operator, loan_committee, admin_dba;
GRANT USAGE ON SCHEMA lending_analysis TO credit_analyst, credit_operator, loan_committee, admin_dba;

GRANT SELECT ON lending_analysis.v_retail_summary, lending_analysis.v_corporate_risk_summary
    TO credit_analyst;

GRANT SELECT, INSERT ON lending_analysis.customers, lending_analysis.loan_applications,
    lending_analysis.credit_assessments, lending_analysis.borrowers, lending_analysis.loan_contracts,
    lending_analysis.collateral TO credit_operator;
GRANT SELECT ON lending_analysis.issued_loans TO credit_operator;
GRANT UPDATE (application_date, loan_purpose, loan_status, principal_ngn, interest_rate_annual,
    tenor_months, monthly_payment_ngn) ON lending_analysis.loan_applications TO credit_operator;
GRANT UPDATE (state, employment_type, salary_ngn, debt_to_income_ratio, credit_score, salary_detected)
    ON lending_analysis.credit_assessments TO credit_operator;
GRANT UPDATE (outstanding_ngn) ON lending_analysis.loan_contracts TO credit_operator;
GRANT UPDATE (collateral_type, appraised_value_ngn) ON lending_analysis.collateral TO credit_operator;

GRANT SELECT ON lending_analysis.customers, lending_analysis.loan_applications,
    lending_analysis.credit_assessments, lending_analysis.issued_loans, lending_analysis.borrowers,
    lending_analysis.borrower_financials, lending_analysis.loan_contracts, lending_analysis.collateral,
    lending_analysis.mv_borrower_risk, lending_analysis.v_retail_summary,
    lending_analysis.v_corporate_risk_summary TO loan_committee;

GRANT SELECT ON ALL TABLES IN SCHEMA lending_analysis TO admin_dba;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA lending_analysis TO admin_dba;
GRANT MAINTAIN ON ALL TABLES IN SCHEMA lending_analysis TO admin_dba;
GRANT pg_read_all_stats TO admin_dba;

GRANT EXECUTE ON FUNCTION lending_analysis.get_credit_risk(text), lending_analysis.report_date(),
    lending_analysis.risk_band(numeric, numeric) TO loan_committee, admin_dba;

COMMIT;
