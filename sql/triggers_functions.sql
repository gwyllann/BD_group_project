-- Правило лимита, классификация риска и построчный аудит.
BEGIN;

CREATE OR REPLACE FUNCTION lending_analysis.report_date()
RETURNS date
LANGUAGE sql IMMUTABLE
AS $$
    SELECT DATE '2026-01-01';
$$;

-- Пороги общие для функции и витрины. Округление используется только при показе доли.
CREATE OR REPLACE FUNCTION lending_analysis.risk_band(p_debt numeric, p_revenue numeric)
RETURNS text
LANGUAGE sql IMMUTABLE STRICT
AS $$
    SELECT CASE
        WHEN p_debt >= p_revenue * 0.60 THEN 'HIGH'
        WHEN p_debt >= p_revenue * 0.30 THEN 'MEDIUM'
        ELSE 'LOW'
    END;
$$;

CREATE OR REPLACE FUNCTION lending_analysis.get_credit_risk(p_borrower_id text)
RETURNS varchar
LANGUAGE plpgsql STABLE
AS $$
DECLARE
    annual_revenue numeric;
    total_debt numeric;
    snapshot_date date := lending_analysis.report_date();
BEGIN
    SELECT revenue_ngn INTO annual_revenue
    FROM lending_analysis.borrower_financials
    WHERE borrower_id = p_borrower_id
      AND fiscal_year = EXTRACT(YEAR FROM snapshot_date)::integer - 1;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Нет годовой отчётности на дату среза для заёмщика %', p_borrower_id
            USING ERRCODE = 'P0002';
    END IF;

    SELECT COALESCE(SUM(outstanding_ngn), 0) INTO total_debt
    FROM lending_analysis.loan_contracts
    WHERE borrower_id = p_borrower_id
      AND signed_on < snapshot_date
      AND outstanding_ngn > 0;

    RETURN lending_analysis.risk_band(total_debt, annual_revenue);
END;
$$;

-- BEFORE срабатывает до вычисляемого revenue_year, поэтому берём год из signed_on.
CREATE OR REPLACE FUNCTION lending_analysis.check_loan_limit()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    previous_year integer := EXTRACT(YEAR FROM NEW.signed_on)::integer - 1;
    annual_revenue numeric;
BEGIN
    SELECT revenue_ngn INTO annual_revenue
    FROM lending_analysis.borrower_financials
    WHERE borrower_id = NEW.borrower_id AND fiscal_year = previous_year;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Нет выручки за % год для заёмщика %', previous_year, NEW.borrower_id
            USING ERRCODE = '23503';
    END IF;

    IF NEW.principal_ngn > annual_revenue * 0.50 THEN
        RAISE EXCEPTION 'Сумма договора % превышает 50%% выручки за % год. Лимит % NGN',
            NEW.contract_id, previous_year, annual_revenue * 0.50
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_check_loan_limit ON lending_analysis.loan_contracts;
CREATE TRIGGER trg_check_loan_limit
BEFORE INSERT OR UPDATE ON lending_analysis.loan_contracts
FOR EACH ROW EXECUTE FUNCTION lending_analysis.check_loan_limit();

-- Права на запись в журнал принадлежат владельцу функции.
CREATE OR REPLACE FUNCTION lending_analysis.audit_trigger_func()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
BEGIN
    INSERT INTO lending_analysis.audit_log
        (table_name, operation, old_row, new_row, login_name, acting_role)
    VALUES (
        TG_TABLE_SCHEMA || '.' || TG_TABLE_NAME,
        TG_OP,
        CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END,
        CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END,
        session_user,
        COALESCE(NULLIF(current_setting('role', true), 'none'), session_user::text)::name
    );
    RETURN NULL;
END;
$$;

-- Все восемь предметных таблиц защищены одним и тем же триггером.
DROP TRIGGER IF EXISTS trg_audit_customers ON lending_analysis.customers;
DROP TRIGGER IF EXISTS trg_audit_contracts ON lending_analysis.loan_contracts;

DO $$
DECLARE
    target_table text;
BEGIN
    FOREACH target_table IN ARRAY ARRAY[
        'customers', 'loan_applications', 'credit_assessments', 'issued_loans',
        'borrowers', 'borrower_financials', 'loan_contracts', 'collateral'
    ]
    LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_audit_change ON lending_analysis.%I', target_table);
        EXECUTE format(
            'CREATE TRIGGER trg_audit_change AFTER INSERT OR UPDATE OR DELETE
             ON lending_analysis.%I FOR EACH ROW EXECUTE FUNCTION lending_analysis.audit_trigger_func()',
            target_table
        );
    END LOOP;
END;
$$;

REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA lending_analysis FROM PUBLIC;
COMMIT;
