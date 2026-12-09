-- 1. Создаем 3 роли (по заданию)
CREATE ROLE credit_analyst LOGIN PASSWORD 'secure123';
CREATE ROLE credit_operator LOGIN PASSWORD 'secure123';
CREATE ROLE loan_committee LOGIN PASSWORD 'secure123';

-- 2. Даем доступ к вашей схеме lending_analysis
GRANT USAGE ON SCHEMA lending_analysis TO credit_analyst, credit_operator, loan_committee;

-- 3. ПРАВА ДЛЯ АНАЛИТИКА (Только чтение обезличенных данных)
-- Аналитик видит финансы, договоры и оценки, но не видит сырые ПДн клиентов (customers)
GRANT SELECT ON lending_analysis.borrowers TO credit_analyst;
GRANT SELECT ON lending_analysis.borrower_financials TO credit_analyst;
GRANT SELECT ON lending_analysis.loan_contracts TO credit_analyst;
GRANT SELECT ON lending_analysis.credit_assessments TO credit_analyst;

-- 4. ПРАВА ДЛЯ ОПЕРАТОРА (Оформление заявок и выдача)
-- Оператор может создавать и менять заявки и выдачи, но не может их удалять
GRANT SELECT, INSERT, UPDATE ON lending_analysis.loan_applications TO credit_operator;
GRANT SELECT, INSERT, UPDATE ON lending_analysis.issued_loans TO credit_operator;
GRANT SELECT ON lending_analysis.customers TO credit_operator;

-- 5. ПРАВА ДЛЯ КОМИТЕТА (Только чтение всей аналитики для принятия решений)
GRANT SELECT ON ALL TABLES IN SCHEMA lending_analysis TO loan_committee;
-- Комитету не нужно видеть сырые логи аудита
REVOKE SELECT ON lending_analysis.audit_log FROM loan_committee;
