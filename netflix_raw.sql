-- ============================================================================
-- Netflix Titles ETL - Raw Staging Table DDL (SQL Server / T-SQL)
-- Author: Piyush
--
-- Notes:
--   * NVARCHAR is used for text columns that contain international/Unicode
--     characters (e.g., Korean, Spanish, Hindi, Turkish titles & names).
--   * Column lengths match verified maximum lengths from netflix_titles.csv
--     with headroom for future loads.
--   * Run this script BEFORE executing netflix_data_extract.py.
-- ============================================================================

IF OBJECT_ID('dbo.netflix_raw', 'U') IS NOT NULL
    DROP TABLE dbo.netflix_raw;
GO

CREATE TABLE [dbo].[netflix_raw] (
    [show_id]      VARCHAR(10)    NOT NULL PRIMARY KEY,
    [type]         VARCHAR(10)    NULL,
    [title]        NVARCHAR(200)  NULL,
    [director]     NVARCHAR(250)  NULL,
    [cast]         NVARCHAR(1000) NULL,
    [country]      NVARCHAR(150)  NULL,
    [date_added]   VARCHAR(20)    NULL,
    [release_year] INT            NULL,
    [rating]       VARCHAR(10)    NULL,
    [duration]     VARCHAR(10)    NULL,
    [listed_in]    NVARCHAR(100)  NULL,
    [description]  NVARCHAR(500)  NULL
);
GO
