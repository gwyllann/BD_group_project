CREATE INDEX IF NOT EXISTS idx_fin_year_profit ON lending_analysis.borrower_financials (fiscal_year, net_profit_ngn DESC);
CREATE INDEX IF NOT EXISTS idx_app_cust_date ON lending_analysis.loan_applications (customer_id, application_date DESC);
CREATE INDEX IF NOT EXISTS idx_issued_loans_dpd ON lending_analysis.issued_loans (dpd_current DESC, loan_id) WHERE dpd_current > 0;
