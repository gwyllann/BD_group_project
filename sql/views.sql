-- Этап 3. Срез на 1 января 2026 года, последний закрытый год — 2025.
BEGIN;

-- Агрегаты по выданным розничным кредитам для кредитного аналитика.
CREATE VIEW lending_analysis.v_retail_summary AS
SELECT date_trunc('month', i.disbursement_date::timestamp)::date AS month_start,
       a.loan_purpose,
       COUNT(*) AS issued_count,
       ROUND(AVG(a.principal_ngn), 2) AS avg_principal_ngn,
       ROUND(100 * AVG(i.default_90d::integer), 2) AS default_90d_pct
FROM lending_analysis.issued_loans AS i
JOIN lending_analysis.loan_applications AS a USING (loan_id)
GROUP BY 1, 2
HAVING COUNT(*) >= 20;

-- Одна строка на компанию с финансовым отчётом за 2025 год.
CREATE MATERIALIZED VIEW lending_analysis.mv_borrower_risk AS
WITH debt AS (
    SELECT borrower_id, COUNT(*) AS open_contracts, SUM(outstanding_ngn) AS total_outstanding_ngn
    FROM lending_analysis.loan_contracts
    WHERE signed_on < DATE '2026-01-01' AND outstanding_ngn > 0
    GROUP BY borrower_id
)
SELECT b.borrower_id, b.industry, DATE '2026-01-01' AS as_of_date, f.fiscal_year,
       f.revenue_ngn, f.net_profit_ngn,
       COALESCE(d.open_contracts, 0) AS open_contracts,
       COALESCE(d.total_outstanding_ngn, 0) AS total_outstanding_ngn,
       ROUND(COALESCE(d.total_outstanding_ngn, 0) / f.revenue_ngn, 4) AS debt_to_revenue,
       CASE
           WHEN d.total_outstanding_ngn >= 0.60 * f.revenue_ngn THEN 'HIGH'
           WHEN d.total_outstanding_ngn >= 0.30 * f.revenue_ngn THEN 'MEDIUM'
           ELSE 'LOW'
       END AS risk_level
FROM lending_analysis.borrower_financials AS f
JOIN lending_analysis.borrowers AS b USING (borrower_id)
LEFT JOIN debt AS d USING (borrower_id)
WHERE f.fiscal_year = 2025;

CREATE VIEW lending_analysis.v_corporate_risk_summary AS
SELECT industry, risk_level, as_of_date, COUNT(*) AS borrower_count,
       ROUND(AVG(debt_to_revenue), 4) AS avg_debt_to_revenue
FROM lending_analysis.mv_borrower_risk
GROUP BY industry, risk_level, as_of_date
HAVING COUNT(*) >= 20;

COMMIT;

-- Обновление от владельца витрины после изменения исходных данных:
-- REFRESH MATERIALIZED VIEW lending_analysis.mv_borrower_risk;
