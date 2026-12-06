-- 1. Топ-5 компаний по чистой прибыли за 2025 год и их долг на дату среза.
-- LEFT JOIN сохраняет в рейтинге компанию без остатка долга.
WITH top_borrowers AS (
    SELECT borrower_id, fiscal_year, net_profit_ngn
    FROM lending_analysis.borrower_financials
    WHERE fiscal_year = 2025
    ORDER BY net_profit_ngn DESC, borrower_id
    LIMIT 5
)
SELECT t.borrower_id, b.industry, t.fiscal_year, t.net_profit_ngn,
       COALESCE(SUM(c.outstanding_ngn), 0) AS total_outstanding_ngn
FROM top_borrowers AS t
JOIN lending_analysis.borrowers AS b USING (borrower_id)
LEFT JOIN lending_analysis.loan_contracts AS c
    ON c.borrower_id = t.borrower_id
   AND c.signed_on < DATE '2026-01-01'
   AND c.outstanding_ngn > 0
GROUP BY t.borrower_id, b.industry, t.fiscal_year, t.net_profit_ngn
ORDER BY t.net_profit_ngn DESC, t.borrower_id;

-- 2. Договоры с обеспечением ниже 80%. У договора без залога покрытие равно нулю.
SELECT c.contract_id, c.borrower_id, c.principal_ngn,
       COALESCE(s.collateral_ngn, 0) AS collateral_ngn,
       ROUND(100 * COALESCE(s.collateral_ngn, 0) / c.principal_ngn, 2) AS coverage_pct
FROM lending_analysis.loan_contracts AS c
LEFT JOIN (
    SELECT contract_id, SUM(appraised_value_ngn) AS collateral_ngn
    FROM lending_analysis.collateral
    GROUP BY contract_id
) AS s USING (contract_id)
WHERE c.signed_on < DATE '2026-01-01'
  AND COALESCE(s.collateral_ngn, 0) < c.principal_ngn * 0.80
ORDER BY coverage_pct, c.contract_id;

-- 3. Количество выдач, сумма и доля дефолтов за 90 дней по целям кредита.
SELECT a.loan_purpose, COUNT(*) AS issued_count,
       SUM(a.principal_ngn) AS total_principal_ngn,
       ROUND(100 * AVG(i.default_90d::integer), 2) AS default_90d_pct
FROM lending_analysis.issued_loans AS i
JOIN lending_analysis.loan_applications AS a USING (loan_id)
GROUP BY a.loan_purpose
ORDER BY default_90d_pct DESC, a.loan_purpose;

-- 4. История заявок розничного клиента, начиная с последней.
SELECT loan_id, application_date, loan_status, principal_ngn
FROM lending_analysis.loan_applications
WHERE customer_id = 'CUS-00247986'
ORDER BY application_date DESC, loan_id;

-- 5. Количество выдач по дням за неделю с 15 по 21 июля 2024 года.
SELECT disbursement_date, COUNT(*) AS issued_count
FROM lending_analysis.issued_loans
WHERE disbursement_date >= DATE '2024-07-15'
  AND disbursement_date < DATE '2024-07-22'
GROUP BY disbursement_date
ORDER BY disbursement_date;

-- 6. Двадцать выданных кредитов с наибольшей текущей просрочкой.
SELECT loan_id, dpd_current
FROM lending_analysis.issued_loans
WHERE dpd_current > 0
ORDER BY dpd_current DESC, loan_id
LIMIT 20;

-- 7. Распределение компаний по отрасли и уровню риска на основе витрины.
SELECT industry, risk_level, as_of_date, borrower_count, avg_debt_to_revenue
FROM lending_analysis.v_corporate_risk_summary
ORDER BY industry, risk_level;
