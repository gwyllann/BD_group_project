import os
import psycopg2
import pandas as pd
from psycopg2.extras import execute_values
from dotenv import load_dotenv

load_dotenv()

def get_connection():
    return psycopg2.connect(
        host=os.getenv("DB_HOST", "localhost"),
        port=os.getenv("DB_PORT", "5432"),
        dbname=os.getenv("DB_NAME", "credit_db"),
        user=os.getenv("DB_USER"),
        password=os.getenv("DB_PASSWORD")
    )

def get_borrower_by_id(borrower_id: str):
    with get_connection() as conn:
        query = "SELECT * FROM lending_analysis.borrowers WHERE borrower_id = %s"
        return pd.read_sql(query, conn, params=(borrower_id,))

def update_contract_outstanding(contract_id: str, new_outstanding: float):
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                "UPDATE lending_analysis.loan_contracts SET outstanding_ngn = %s WHERE contract_id = %s",
                (new_outstanding, contract_id)
            )
            if cur.rowcount == 0:
                raise ValueError(f"Contract {contract_id} not found")
        conn.commit()
        print(f"Contract {contract_id} updated")
    except Exception as e:
        conn.rollback()
        print(f"Rollback: {e}")
    finally:
        conn.close()

def export_risk_mart_to_csv(filename="borrower_risk_mart.csv"):
    with get_connection() as conn:
        query = "SELECT * FROM lending_analysis.mv_borrower_risk"
        df = pd.read_sql(query, conn)
        df.to_csv(filename, index=False)
        print(f"Exported {len(df)} rows to {filename}")
        return df

def check_data_quality(df: pd.DataFrame, key_column: str):
    print("\n--- Data Quality Report ---")
    print(f"Total rows: {len(df)}")
    print(f"Missing values:\n{df.isna().sum()}")
    print(f"Duplicates: {df.duplicated(subset=[key_column]).sum()}")
    print("---------------------------\n")

if __name__ == "__main__":
    print("Testing SELECT...")
    print(get_borrower_by_id("ORG-000001").head())
    print("\nTesting MV export...")
    df_mart = export_risk_mart_to_csv()
    check_data_quality(df_mart, key_column="borrower_id")
