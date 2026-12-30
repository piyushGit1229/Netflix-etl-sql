# Netflix Titles ETL & SQL Analytics Pipeline

![Python](https://img.shields.io/badge/Python-3.10+-3776AB?logo=python&logoColor=white)
![Pandas](https://img.shields.io/badge/Pandas-2.0+-150458?logo=pandas&logoColor=white)
![SQL Server](https://img.shields.io/badge/SQL_Server-T--SQL-CC2927?logo=microsoftsqlserver&logoColor=white)
![SQLAlchemy](https://img.shields.io/badge/SQLAlchemy-2.0+-D71F00)
![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)

An end-to-end **Extract, Transform, Load (ETL)** and **SQL analytics** project built by **Piyush** using **Python (Pandas, SQLAlchemy, pyodbc)** and **Microsoft SQL Server (T-SQL)**. It ingests raw Netflix catalog data (`netflix_titles.csv`), handles Unicode characters, cleans and normalizes multi-valued columns into relational tables, imputes missing countries, and answers key business questions with SQL.

---

## Architecture

```mermaid
flowchart LR
    A["netflix_titles.csv<br/>(8,807 raw rows)"] --> B["netflix_data_extract.py<br/>(Python + Pandas + SQLAlchemy)"]
    C["netflix_raw.sql<br/>(NVARCHAR Staging DDL)"] --> D[("SQL Server<br/>dbo.netflix_raw")]
    B --> D
    D --> E["netflix_data_analysis.sql<br/>(Dedup, Clean, Normalize & Impute)"]
    E --> F[("Clean Relational Schema<br/>dbo.netflix + 4 Bridge Tables")]
    F --> G["Business Insights<br/>(5 Analytical SQL Queries)"]
```

---

## Project Structure

```text
Netflix_ETL/
├── .gitignore                # Excludes .env, secrets, Python caches, IDE files & DB artifacts
├── LICENSE                   # MIT License (Copyright © 2026 Piyush)
├── README.md                 # Project documentation
├── requirements.txt          # Python dependencies
├── netflix_titles.csv        # Source dataset (8,807 Netflix Movies & TV Shows)
├── netflix_raw.sql           # Step 1: Staging table DDL (Unicode-safe NVARCHAR schema)
├── netflix_data_extract.py   # Step 2: Python ETL loader into dbo.netflix_raw
└── netflix_data_analysis.sql # Step 3: Cleaning, normalization, imputation & analysis
```

---

## Dataset Overview

The dataset (`netflix_titles.csv`) covers Netflix titles released between **1925** and **2021**:

| Metric | Value |
| --- | ---: |
| Total raw rows | `8,807` |
| Movies | `6,131` |
| TV Shows | `2,676` |
| Clean deduplicated rows | `8,804` |
| Duplicate `(UPPER(title), type)` pairs removed | `3` |
| Rows with missing `director` | `2,634` |
| Rows with missing `cast` | `825` |
| Rows with missing `country` | `831` |
| Rows with missing `date_added` | `10` |
| Rows with missing `rating` | `4` |
| Rows with missing `duration` (swapped into `rating`) | `3` |

> **Unicode preservation:** International titles and names appear across `title` (223 rows), `director` (355 rows), `cast` (1,324 rows), and `description` (1,297 rows) — including Korean (`반드시 잡는다` in `s5023`), Spanish, Hindi, and Turkish text. All affected columns use `NVARCHAR` in SQL Server to avoid character corruption.

---

## Data Cleaning & Normalization

`netflix_data_analysis.sql` executes a fully re-runnable transformation pipeline:

1. **Deduplication:** Removes 3 duplicate `(UPPER(title), type)` entries (`Love in a Puff`, `Esperando la carroza`, `Sin Senos Sí Hay Paraíso`), keeping the lowest `show_id`.
2. **Type Conversion:** Converts `date_added` from `VARCHAR` to SQL Server `DATE`.
3. **Swapped Column Fix:** Repairs 3 Louis C.K. movies (`s5542`, `s5795`, `s5814`) whose durations (`74 min`, `84 min`, `66 min`) landed in `rating`, setting `rating = NULL` and restoring `duration`.
4. **Normalization (1NF):** Splits comma-separated attributes (`director`, `listed_in`, `country`, `cast`) using `CROSS APPLY STRING_SPLIT(...)`, trims whitespace, removes empty tokens, and applies `SELECT DISTINCT` to prevent intra-row duplicates.
5. **Missing Country Imputation:** Infers missing `country` values using directors' known countries from other titles in the dataset — imputing **209 `(show_id, country)` pairs across 171 titles**.

### Relational Schema & Verified Row Counts

| Table | Purpose | Primary Key / Grain | Row Count |
| --- | --- | --- | ---: |
| `dbo.netflix_raw` | Raw staging table | `show_id` | `8,807` |
| `dbo.netflix` | Core cleaned titles table | `show_id` | `8,804` |
| `dbo.netflix_directors` | Normalized title-to-director bridge | `(show_id, director)` | `6,975` |
| `dbo.netflix_genre` | Normalized title-to-genre bridge | `(show_id, genre)` | `19,314` |
| `dbo.netflix_country` | Normalized title-to-country bridge (after imputation) | `(show_id, country)` | `10,217` |
| `dbo.netflix_cast` | Normalized title-to-cast bridge | `(show_id, cast_member)` | `64,085` |

---

## Getting Started

### Prerequisites

- **Python 3.10+**
- **Microsoft SQL Server** (e.g., SQL Server Express)
- **ODBC Driver 17 for SQL Server** (or update `DB_DRIVER` in `.env`)
- **SQL Server Management Studio (SSMS)** or `sqlcmd`

### 1. Clone the repository

```bash
git clone https://github.com/<your-username>/Netflix_ETL.git
cd Netflix_ETL
```

### 2. Install Python dependencies

```bash
python -m venv .venv
# Windows (PowerShell)
.venv\Scripts\Activate.ps1
# macOS / Linux
# source .venv/bin/activate

pip install -r requirements.txt
```

### 3. Configure database connection

No `.env` or credential files are stored in the repository, and `.env*` files are excluded via [`.gitignore`](.gitignore). Set your configuration locally using environment variables (or create your own local `.env` file, which Git will ignore):

```powershell
# Windows (PowerShell)
$env:DB_SERVER = "PIYUSH\SQLEXPRESS"
$env:DB_DATABASE = "master"
$env:DB_DRIVER = "ODBC Driver 17 for SQL Server"
$env:DB_TRUSTED_CONNECTION = "yes"
```

If using SQL Server Authentication instead of Windows Authentication, set `DB_TRUSTED_CONNECTION=no` along with `DB_USERNAME` and `DB_PASSWORD` in your local environment or local `.env` file (never commit them).

Optional ETL settings:
- `CSV_PATH` (default: `netflix_titles.csv`)
- `RAW_TABLE` (default: `netflix_raw`)
- `IF_EXISTS` (default: `append`)

### 4. Run the ETL pipeline

1. **Create the raw staging table** in SQL Server by executing [`netflix_raw.sql`](netflix_raw.sql).
2. **Extract & load the CSV** into `dbo.netflix_raw`:
   ```bash
   python netflix_data_extract.py
   ```
3. **Clean, normalize, impute, and analyze** by executing [`netflix_data_analysis.sql`](netflix_data_analysis.sql) in SSMS (or `sqlcmd`).

---

## Key Analytical Insights

Summary of verified results produced by the 5 queries in `netflix_data_analysis.sql`:

| # | Business Question | Key Result |
| --- | --- | --- |
| **Q1** | Directors who created both Movies & TV Shows | **83 directors** total; led by **Marcus Raboy** (15 Movies, 1 TV Show) and **Anurag Kashyap** (8 Movies, 1 TV Show) |
| **Q2** | Country with the highest number of Comedy movies | **United States** (**686** movies), followed by **India** (336) and **Canada** (95) |
| **Q3** | Top Movie director per year (by `date_added`) | **Rajiv Chilaka** led 2021 (**17** movies); **Jan Suter** led 2018 (**12**); **Youssef Chahine** led 2020 (**11**) |
| **Q4** | Average Movie duration by genre | Longest: **Classic Movies** (`118.6 min`), **Action & Adventure** (`113.5 min`); shortest: **Stand-Up Comedy** (`67.3 min`), **Movies** (`47.0 min`) |
| **Q5** | Directors with both Comedy & Horror movies | **55 directors** total; led by **Kevin Smith** (5 Comedy, 3 Horror), **Poj Arnon** (3 Comedy, 5 Horror), and **Steve Brill** (5 Comedy, 1 Horror) |

---

## Future Improvements

- Automate orchestration with **Apache Airflow**, **Prefect**, or **GitHub Actions**
- Add unit tests for CSV validation and SQL transformation checks (`pytest`)
- Connect cleaned tables to a **Power BI** or **Tableau** dashboard

---

## Author

**Piyush**

## License

This project is licensed under the [MIT License](LICENSE).
