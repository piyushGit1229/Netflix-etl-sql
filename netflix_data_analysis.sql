-- ============================================================================
-- Netflix Titles ETL - Data Cleaning, Normalization & Analysis (SQL Server)
-- Author: Piyush
--
-- Prerequisites:
--   1. Run netflix_raw.sql to create dbo.netflix_raw.
--   2. Run netflix_data_extract.py to load netflix_titles.csv into dbo.netflix_raw.
--
-- Sections:
--   Part 1: Data Quality Checks
--   Part 2: Cleaning & Normalization (builds clean core + bridge tables)
--   Part 3: Missing Country Imputation
--   Part 4: Row Count Verification
--   Part 5: Business & Analytical Queries
-- ============================================================================


-- ============================================================================
-- PART 1: DATA QUALITY CHECKS
-- ============================================================================

-- 1.1 Verify Unicode / foreign character preservation (Korean title)
SELECT *
FROM dbo.netflix_raw
WHERE show_id = 's5023';

-- 1.2 Check for duplicate primary keys (expected: 0 rows)
SELECT show_id, COUNT(*) AS cnt
FROM dbo.netflix_raw
GROUP BY show_id
HAVING COUNT(*) > 1;

-- 1.3 Check for duplicate titles of the same type (expected: 3 pairs)
SELECT *
FROM dbo.netflix_raw
WHERE CONCAT(UPPER(title), '|', type) IN (
    SELECT CONCAT(UPPER(title), '|', type)
    FROM dbo.netflix_raw
    GROUP BY UPPER(title), type
    HAVING COUNT(*) > 1
)
ORDER BY title;

-- 1.4 Inspect rows where duration is NULL (duration values landed in rating)
SELECT show_id, type, title, rating, duration
FROM dbo.netflix_raw
WHERE duration IS NULL;


-- ============================================================================
-- PART 2: CLEANING & NORMALIZATION
-- ============================================================================

-- Drop existing derived tables so this script is safely re-runnable
DROP TABLE IF EXISTS dbo.netflix_directors;
DROP TABLE IF EXISTS dbo.netflix_genre;
DROP TABLE IF EXISTS dbo.netflix_country;
DROP TABLE IF EXISTS dbo.netflix_cast;
DROP TABLE IF EXISTS dbo.netflix;
GO

-- 2.1 Core deduplicated & typed table (8,804 rows from 8,807 raw rows)
--     * Removes duplicate (UPPER(title), type) rows keeping lowest show_id
--     * Converts date_added from VARCHAR to DATE
--     * Fixes swapped rating/duration values on NULL-duration Movie rows
WITH dedup_cte AS (
    SELECT *,
           ROW_NUMBER() OVER (
               PARTITION BY UPPER(title), type
               ORDER BY show_id
           ) AS rn
    FROM dbo.netflix_raw
)
SELECT
    show_id,
    type,
    title,
    CAST(date_added AS DATE) AS date_added,
    release_year,
    CASE WHEN duration IS NULL THEN NULL ELSE rating END AS rating,
    CASE WHEN duration IS NULL THEN rating ELSE duration END AS duration,
    description
INTO dbo.netflix
FROM dedup_cte
WHERE rn = 1;
GO

ALTER TABLE dbo.netflix
ADD CONSTRAINT PK_netflix PRIMARY KEY (show_id);
GO

-- 2.2 Normalized bridge table: netflix_directors
SELECT DISTINCT
    n.show_id,
    TRIM(s.value) AS director
INTO dbo.netflix_directors
FROM dbo.netflix n
INNER JOIN dbo.netflix_raw nr ON n.show_id = nr.show_id
CROSS APPLY STRING_SPLIT(nr.director, ',') s
WHERE NULLIF(TRIM(s.value), '') IS NOT NULL;
GO

-- 2.3 Normalized bridge table: netflix_genre
SELECT DISTINCT
    n.show_id,
    TRIM(s.value) AS genre
INTO dbo.netflix_genre
FROM dbo.netflix n
INNER JOIN dbo.netflix_raw nr ON n.show_id = nr.show_id
CROSS APPLY STRING_SPLIT(nr.listed_in, ',') s
WHERE NULLIF(TRIM(s.value), '') IS NOT NULL;
GO

-- 2.4 Normalized bridge table: netflix_country
SELECT DISTINCT
    n.show_id,
    TRIM(s.value) AS country
INTO dbo.netflix_country
FROM dbo.netflix n
INNER JOIN dbo.netflix_raw nr ON n.show_id = nr.show_id
CROSS APPLY STRING_SPLIT(nr.country, ',') s
WHERE NULLIF(TRIM(s.value), '') IS NOT NULL;
GO

-- 2.5 Normalized bridge table: netflix_cast
SELECT DISTINCT
    n.show_id,
    TRIM(s.value) AS cast_member
INTO dbo.netflix_cast
FROM dbo.netflix n
INNER JOIN dbo.netflix_raw nr ON n.show_id = nr.show_id
CROSS APPLY STRING_SPLIT(nr.[cast], ',') s
WHERE NULLIF(TRIM(s.value), '') IS NOT NULL;
GO


-- ============================================================================
-- PART 3: MISSING COUNTRY IMPUTATION
-- ============================================================================

-- Populate missing country values by inferring a director's known country/countries
-- from other titles they directed (only inserts new, distinct pairs).
WITH director_country_map AS (
    SELECT DISTINCT
        nd.director,
        nc.country
    FROM dbo.netflix_country nc
    INNER JOIN dbo.netflix_directors nd ON nc.show_id = nd.show_id
)
INSERT INTO dbo.netflix_country (show_id, country)
SELECT DISTINCT
    nd.show_id,
    dcm.country
FROM dbo.netflix_raw nr
INNER JOIN dbo.netflix n ON nr.show_id = n.show_id
INNER JOIN dbo.netflix_directors nd ON nr.show_id = nd.show_id
INNER JOIN director_country_map dcm ON nd.director = dcm.director
WHERE nr.country IS NULL
  AND NOT EXISTS (
      SELECT 1
      FROM dbo.netflix_country existing
      WHERE existing.show_id = nd.show_id
        AND existing.country = dcm.country
  );
GO


-- ============================================================================
-- PART 4: ROW COUNT VERIFICATION
-- ============================================================================

SELECT 'netflix_raw' AS table_name, COUNT(*) AS row_count FROM dbo.netflix_raw
UNION ALL
SELECT 'netflix', COUNT(*) FROM dbo.netflix
UNION ALL
SELECT 'netflix_directors', COUNT(*) FROM dbo.netflix_directors
UNION ALL
SELECT 'netflix_genre', COUNT(*) FROM dbo.netflix_genre
UNION ALL
SELECT 'netflix_country', COUNT(*) FROM dbo.netflix_country
UNION ALL
SELECT 'netflix_cast', COUNT(*) FROM dbo.netflix_cast;
GO


-- ============================================================================
-- PART 5: BUSINESS & ANALYTICAL QUERIES
-- ============================================================================

-- Q1. For each director who has created BOTH Movies and TV Shows, count the
--     number of Movies and TV Shows in separate columns.
SELECT
    nd.director,
    COUNT(DISTINCT CASE WHEN n.type = 'Movie' THEN n.show_id END) AS no_of_movies,
    COUNT(DISTINCT CASE WHEN n.type = 'TV Show' THEN n.show_id END) AS no_of_tv_shows
FROM dbo.netflix n
INNER JOIN dbo.netflix_directors nd ON n.show_id = nd.show_id
GROUP BY nd.director
HAVING COUNT(DISTINCT n.type) > 1
ORDER BY (COUNT(DISTINCT n.show_id)) DESC, nd.director;

-- Q2. Which country has the highest number of Comedy movies?
SELECT TOP 1
    nc.country,
    COUNT(DISTINCT ng.show_id) AS no_of_comedy_movies
FROM dbo.netflix_genre ng
INNER JOIN dbo.netflix_country nc ON ng.show_id = nc.show_id
INNER JOIN dbo.netflix n ON ng.show_id = n.show_id
WHERE ng.genre = 'Comedies'
  AND n.type = 'Movie'
GROUP BY nc.country
ORDER BY no_of_comedy_movies DESC;

-- Q3. For each year (by date_added to Netflix), which director released the
--     maximum number of Movies?
WITH movies_per_year AS (
    SELECT
        nd.director,
        YEAR(n.date_added) AS date_year,
        COUNT(DISTINCT n.show_id) AS no_of_movies
    FROM dbo.netflix n
    INNER JOIN dbo.netflix_directors nd ON n.show_id = nd.show_id
    WHERE n.type = 'Movie'
      AND n.date_added IS NOT NULL
    GROUP BY nd.director, YEAR(n.date_added)
),
ranked AS (
    SELECT
        date_year,
        director,
        no_of_movies,
        ROW_NUMBER() OVER (
            PARTITION BY date_year
            ORDER BY no_of_movies DESC, director ASC
        ) AS rn
    FROM movies_per_year
)
SELECT date_year, director, no_of_movies
FROM ranked
WHERE rn = 1
ORDER BY date_year;

-- Q4. What is the average duration (in minutes) of Movies in each genre?
SELECT
    ng.genre,
    CAST(AVG(CAST(REPLACE(n.duration, ' min', '') AS FLOAT)) AS DECIMAL(6, 1)) AS avg_duration_min,
    COUNT(DISTINCT n.show_id) AS movie_count
FROM dbo.netflix n
INNER JOIN dbo.netflix_genre ng ON n.show_id = ng.show_id
WHERE n.type = 'Movie'
  AND n.duration IS NOT NULL
GROUP BY ng.genre
ORDER BY avg_duration_min DESC;

-- Q5. Find directors who have created BOTH Comedy and Horror movies, along
--     with their count of each.
SELECT
    nd.director,
    COUNT(DISTINCT CASE WHEN ng.genre = 'Comedies' THEN n.show_id END) AS no_of_comedy_movies,
    COUNT(DISTINCT CASE WHEN ng.genre = 'Horror Movies' THEN n.show_id END) AS no_of_horror_movies
FROM dbo.netflix n
INNER JOIN dbo.netflix_genre ng ON n.show_id = ng.show_id
INNER JOIN dbo.netflix_directors nd ON n.show_id = nd.show_id
WHERE n.type = 'Movie'
  AND ng.genre IN ('Comedies', 'Horror Movies')
GROUP BY nd.director
HAVING COUNT(DISTINCT ng.genre) = 2
ORDER BY (COUNT(DISTINCT n.show_id)) DESC, nd.director;
GO
