"""Netflix Titles ETL - Extract & Load Script.

Reads `netflix_titles.csv`, prints basic data quality checks, and loads the
raw dataset into SQL Server (`dbo.netflix_raw`) using SQLAlchemy + pyodbc.

Author: Piyush
"""

from __future__ import annotations

import os
from pathlib import Path

import pandas as pd
import sqlalchemy as sal
from sqlalchemy.engine import URL

try:
    from dotenv import load_dotenv
except ImportError:  # pragma: no cover - optional convenience dependency
    load_dotenv = None


DEFAULT_SERVER = r"PIYUSH\SQLEXPRESS"
DEFAULT_DATABASE = "master"
DEFAULT_DRIVER = "ODBC Driver 17 for SQL Server"
DEFAULT_CSV_PATH = "netflix_titles.csv"
DEFAULT_TABLE_NAME = "netflix_raw"


def load_dataset(csv_path: str | Path = DEFAULT_CSV_PATH) -> pd.DataFrame:
    """Read the Netflix titles CSV using UTF-8 encoding."""
    path = Path(csv_path)
    if not path.is_file():
        raise FileNotFoundError(f"Dataset file not found: {path.resolve()}")
    return pd.read_csv(path, encoding="utf-8")


def print_dataset_summary(df: pd.DataFrame) -> None:
    """Display row counts, missing values, and sample quality checks."""
    print(f"Loaded {len(df):,} rows and {len(df.columns)} columns.")
    if "description" in df.columns:
        max_desc_len = df["description"].dropna().astype(str).str.len().max()
        print(f"Max description length: {max_desc_len}")

    print("\nMissing values per column:")
    print(df.isna().sum().to_string())

    if "show_id" in df.columns:
        sample = df.loc[df["show_id"] == "s5023", ["show_id", "type", "title", "country"]]
        if not sample.empty:
            print("\nUnicode sample check (show_id = s5023):")
            print(sample.to_string(index=False))


def build_connection_url() -> URL:
    """Build a SQLAlchemy MSSQL connection URL from environment variables."""
    server = os.getenv("DB_SERVER", DEFAULT_SERVER)
    database = os.getenv("DB_DATABASE", DEFAULT_DATABASE)
    driver = os.getenv("DB_DRIVER", DEFAULT_DRIVER)
    username = os.getenv("DB_USERNAME")
    password = os.getenv("DB_PASSWORD")
    trusted = os.getenv("DB_TRUSTED_CONNECTION", "yes").strip().lower() in {
        "yes",
        "true",
        "1",
    }

    query: dict[str, str] = {"driver": driver}
    if username and password:
        return URL.create(
            "mssql+pyodbc",
            username=username,
            password=password,
            host=server,
            database=database,
            query=query,
        )

    if trusted:
        query["Trusted_Connection"] = "yes"

    return URL.create(
        "mssql+pyodbc",
        host=server,
        database=database,
        query=query,
    )


def load_to_sql_server(
    df: pd.DataFrame,
    table_name: str = DEFAULT_TABLE_NAME,
    if_exists: str = "append",
    chunksize: int = 500,
) -> None:
    """Load a DataFrame into SQL Server inside a transaction."""
    connection_url = build_connection_url()
    engine = sal.create_engine(connection_url, fast_executemany=True)
    try:
        with engine.begin() as conn:
            df.to_sql(
                name=table_name,
                con=conn,
                index=False,
                if_exists=if_exists,
                chunksize=chunksize,
            )
    finally:
        engine.dispose()


def main() -> None:
    if load_dotenv is not None:
        load_dotenv()

    csv_path = os.getenv("CSV_PATH", DEFAULT_CSV_PATH)
    table_name = os.getenv("RAW_TABLE", DEFAULT_TABLE_NAME)
    if_exists = os.getenv("IF_EXISTS", "append")

    df = load_dataset(csv_path)
    print_dataset_summary(df)

    print(f"\nLoading data into SQL Server table 'dbo.{table_name}' (if_exists='{if_exists}')...")
    load_to_sql_server(df, table_name=table_name, if_exists=if_exists)
    print("Load completed successfully.")


if __name__ == "__main__":
    main()
