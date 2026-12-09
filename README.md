# BD_group_project
## Результаты EXPLAIN ANALYZE

| Запрос | Индекс | Время до (ms) | Время после (ms) | Скан до/после |
|---|---|---|---|---|
| ТОП-5 по прибыли | idx_fin_year_profit | 19.295 | 0.906 | Parallel Seq Scan -> Index Scan |
| История заявок | idx_app_cust_date | 0.104 | 0.085 | Seq Scan -> Bitmap Index Scan |
| Просрочка > 0 | idx_issued_loans_dpd | 0.064 | 0.034 | Seq Scan -> Index Only Scan |
