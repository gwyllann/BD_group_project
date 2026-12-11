--Функция расчета кредитного риска--
CREATE OR REPLACE FUNCTION lending_analysis.get_credit_risk(p_borrower_id text) 
RETURNS VARCHAR AS $$
DECLARE
    v_outstanding NUMERIC;
    v_revenue NUMERIC;
    v_ratio NUMERIC;
    v_risk VARCHAR;
BEGIN
    -- Считаем общий непогашенный долг компании
    SELECT COALESCE(SUM(outstanding_ngn), 0) INTO v_outstanding 
    FROM lending_analysis.loan_contracts WHERE borrower_id = p_borrower_id;
    
    -- Берем выручку за последний год
    SELECT COALESCE(revenue_ngn, 1) INTO v_revenue 
    FROM lending_analysis.borrower_financials 
    WHERE borrower_id = p_borrower_id 
    ORDER BY fiscal_year DESC LIMIT 1;
    
    v_ratio := v_outstanding / v_revenue;

    IF v_ratio > 0.8 THEN v_risk := 'HIGH';
    ELSIF v_ratio > 0.4 THEN v_risk := 'MEDIUM';
    ELSE v_risk := 'LOW';
    END IF;

    RETURN v_risk;
END;
$$ LANGUAGE plpgsql;




--Триггер бизнес-логики (Проверка 50% от выручки)--
CREATE OR REPLACE FUNCTION lending_analysis.check_loan_limit() 
RETURNS TRIGGER AS $$
DECLARE
    v_revenue NUMERIC;
BEGIN
    -- Ищем выручку заемщика за год, предшествующий подписанию договора
    SELECT revenue_ngn INTO v_revenue 
    FROM lending_analysis.borrower_financials 
    WHERE borrower_id = NEW.borrower_id AND fiscal_year = NEW.revenue_year;

    -- Если сумма кредита больше 50% выручки, выбрасываем ошибку
    IF NEW.principal_ngn > (v_revenue * 0.5) THEN
        RAISE EXCEPTION 'Отказ: Сумма кредита (% NGN) превышает 50%% от выручки заемщика (% NGN).', 
        NEW.principal_ngn, v_revenue;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_check_loan_limit
BEFORE INSERT OR UPDATE ON lending_analysis.loan_contracts
FOR EACH ROW EXECUTE FUNCTION lending_analysis.check_loan_limit();



--Триггер аудита--
CREATE OR REPLACE FUNCTION lending_analysis.audit_trigger_func() 
RETURNS TRIGGER AS $$
BEGIN
    IF (TG_OP = 'DELETE') THEN
        INSERT INTO lending_analysis.audit_log 
        (table_name, operation, old_row, new_row, login_name, acting_role)
        VALUES (TG_TABLE_NAME, 'DELETE', to_jsonb(OLD), NULL, session_user, current_user);
        RETURN OLD;
    ELSIF (TG_OP = 'UPDATE') THEN
        INSERT INTO lending_analysis.audit_log 
        (table_name, operation, old_row, new_row, login_name, acting_role)
        VALUES (TG_TABLE_NAME, 'UPDATE', to_jsonb(OLD), to_jsonb(NEW), session_user, current_user);
        RETURN NEW;
    ELSIF (TG_OP = 'INSERT') THEN
        INSERT INTO lending_analysis.audit_log 
        (table_name, operation, old_row, new_row, login_name, acting_role)
        VALUES (TG_TABLE_NAME, 'INSERT', NULL, to_jsonb(NEW), session_user, current_user);
        RETURN NEW;
    END IF;
    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

-- Навешиваем аудит на таблицу клиентов (там ПДн) и на договоры (коммерческая тайна)
CREATE TRIGGER trg_audit_customers
AFTER INSERT OR UPDATE OR DELETE ON lending_analysis.customers
FOR EACH ROW EXECUTE FUNCTION lending_analysis.audit_trigger_func();

CREATE TRIGGER trg_audit_contracts
AFTER INSERT OR UPDATE OR DELETE ON lending_analysis.loan_contracts
FOR EACH ROW EXECUTE FUNCTION lending_analysis.audit_trigger_func();
