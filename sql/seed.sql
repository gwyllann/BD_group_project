-- Детерминированные учебные данные по корпоративным кредитам.
BEGIN;

INSERT INTO lending_analysis.borrowers (borrower_id, industry)
SELECT 'ORG-' || lpad(i::text, 6, '0'),
       (ARRAY['retail', 'manufacturing', 'transport', 'services'])[i % 4 + 1]
FROM generate_series(1, 60000) AS borrower(i);

INSERT INTO lending_analysis.borrower_financials (borrower_id, fiscal_year, revenue_ngn, net_profit_ngn)
SELECT b.borrower_id, y.fiscal_year,
       2000000 + (seq.i * 931 % 4000000) + (y.fiscal_year - 2023) * 95000,
       (seq.i * 1013 % 1700000) - 180000 + (y.fiscal_year - 2023) * 25000
FROM lending_analysis.borrowers AS b
CROSS JOIN generate_series(2023, 2025) AS y(fiscal_year)
CROSS JOIN LATERAL (VALUES (right(b.borrower_id, 6)::integer)) AS seq(i);

WITH amounts AS (
    SELECT f.borrower_id, seq.i, n.contract_no, f.fiscal_year + 1 AS signed_year,
           round(f.revenue_ngn * (24 + (seq.i + n.contract_no * 13) % 25) / 100, 2) AS principal
    FROM lending_analysis.borrower_financials AS f
    CROSS JOIN LATERAL (VALUES (right(f.borrower_id, 6)::integer)) AS seq(i)
    CROSS JOIN generate_series(1, 2 + seq.i % 3) AS n(contract_no)
    WHERE f.fiscal_year = 2023 + n.contract_no % 2
)
INSERT INTO lending_analysis.loan_contracts
    (contract_id, borrower_id, signed_on, principal_ngn, outstanding_ngn)
SELECT 'CTR-' || lpad(i::text, 6, '0') || '-' || lpad(contract_no::text, 2, '0'),
       borrower_id, make_date(signed_year, 1, 1) + (i * 13 + contract_no * 29) % 360,
       principal,
       CASE WHEN i % 11 = 0 THEN 0
            ELSE round(principal * (30 + (i + contract_no * 17) % 71) / 100, 2)
       END
FROM amounts;

INSERT INTO lending_analysis.collateral (contract_id, item_no, collateral_type, appraised_value_ngn)
SELECT c.contract_id, item.n,
       (ARRAY['equipment', 'vehicle', 'inventory'])[(seq.i + item.n) % 3 + 1],
       round(c.principal_ngn * (24 + (seq.i + item.n * 11) % 51) / 100, 2)
FROM lending_analysis.loan_contracts AS c
CROSS JOIN LATERAL (VALUES (right(c.borrower_id, 6)::integer)) AS seq(i)
CROSS JOIN generate_series(1, seq.i % 3) AS item(n)
WHERE seq.i % 13 <> 0;

COMMIT;
