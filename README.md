# BD_group_project
## Результаты EXPLAIN ANALYZE

| Запрос | Индекс | Время до (ms) | Время после (ms) | Скан до/после |
|---|---|---|---|---|
| ТОП-5 по прибыли | idx_fin_year_profit | 19.295 | 0.906 | Parallel Seq Scan -> Index Scan |
| История заявок | idx_app_cust_date | 0.104 | 0.085 | Seq Scan -> Bitmap Index Scan |
| Просрочка > 0 | idx_issued_loans_dpd | 0.064 | 0.034 | Seq Scan -> Index Only Scan |

Обоснование создания триггеров:

Функция расчета риска (get_credit_risk) необходима для автоматизации скоринга. Она рассчитывает соотношение долга к выручке (Debt-to-Income), что позволяет бизнесу быстро принимать решения по заемщикам без ручного пересчета.

Триггер проверки лимита (check_loan_limit) реализует жесткое бизнес-правило банка: кредитная нагрузка на компанию не должна превышать 50% от её годовой выручки. Триггер на уровне БД гарантирует, что даже при ошибке в коде приложения или ручном изменении данных через консоль, опасный кредит не будет выдан.

Триггер аудита (audit_trigger_func) внедрен для соблюдения 152-ФЗ и защиты коммерческой тайны. Он логирует любые изменения в таблицах customers (ПДн) и loan_contracts (суммы кредитов). База данных сама фиксирует, кто, когда и какие именно данные изменил.



Демонстрация реализации аудита:
Если оператор изменит сумму кредита, БД автоматически запишет это в audit_log.

sql
-- Пример изменения данных
UPDATE lending_analysis.loan_contracts 
SET outstanding_ngn = 500000 WHERE contract_id = 'CTR-000001-01';

-- Проверка лога (запись создалась автоматически)
SELECT login_name, acting_role, table_name, operation, old_row, new_row 
FROM lending_analysis.audit_log 
WHERE table_name = 'loan_contracts' ORDER BY audit_id DESC LIMIT 1;
Результат покажет, какой пользователь сделал запрос (login_name), какую роль использовал, и в формате JSON сохранит старую и новую сумму.




Для сбора статистики по тяжелым запросам использовалось стандартное расширение PostgreSQL pg_stat_statements. Оно позволяет администратору выявлять "узкие места" и понимать, какие индексы нужны для оптимизации


-- 1. Самые ресурсоемкие (тяжелые) запросы
-- Требует установленного расширения: CREATE EXTENSION pg_stat_statements;
SELECT query, calls, total_exec_time, mean_exec_time 
FROM pg_stat_statements 
ORDER BY total_exec_time DESC LIMIT 5;

-- 2. Использование индексов (какие индексы реально работают, а какие простаивают)
SELECT relname AS table_name, indexrelname AS index_name, idx_scan, idx_tup_read
FROM pg_stat_user_indexes
ORDER BY idx_scan DESC;

-- 3. Использование диска (какие таблицы занимают больше всего места)
SELECT relname AS table_name, 
       pg_size_pretty(pg_total_relation_size(relid)) AS total_size
FROM pg_catalog.pg_statio_user_tables
ORDER BY pg_total_relation_size(relid) DESC;



Демонстрация разграничения прав доступа:
Для проверки того, что аналитик не может удалять данные, выполним следующий тест:

sql
-- Переключаемся на роль аналитика
SET ROLE credit_analyst;

-- Пытаемся удалить договор
DELETE FROM lending_analysis.loan_contracts WHERE contract_id = 'CTR-000001-01';
Ожидаемый результат (ошибка БД):
ERROR: permission denied for table loan_contracts

Это доказывает, что матрица доступа (DCL) настроена корректно, и аналитик может только читать данные, не имея прав на их изменение или удаление.
