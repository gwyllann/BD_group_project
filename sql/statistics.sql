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
