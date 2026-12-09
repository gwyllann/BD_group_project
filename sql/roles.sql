-- Создание ролей
CREATE ROLE credit_analyst LOGIN PASSWORD 'secure_password_1';
CREATE ROLE credit_operator LOGIN PASSWORD 'secure_password_2';
CREATE ROLE loan_committee LOGIN PASSWORD 'secure_password_3';

-- Выдача прав на схему
GRANT USAGE ON SCHEMA public TO credit_analyst, credit_operator, loan_committee;

-- Права для оператора (может добавлять и менять данные)
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO credit_operator;

-- Права для аналитика (только чтение, возможно только через VIEW)
GRANT SELECT ON ALL TABLES IN SCHEMA public TO credit_analyst;

-- Права для кредитного комитета (только чтение)
GRANT SELECT ON ALL TABLES IN SCHEMA public TO loan_committee;
