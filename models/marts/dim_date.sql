-- Generate one row per day across the full order date range.
-- Use consecutive day numbers to avoid missing dates.
-- Use YYYYMMDD as the date key and ISO weekday numbers for consistency.

WITH date_numbers AS (
    SELECT
        ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1 AS day_number
    FROM TABLE(GENERATOR(ROWCOUNT => 401))
),

dates AS (
    SELECT
        DATEADD(day, day_number, '2024-01-01'::DATE) AS full_date
    FROM date_numbers
)

SELECT
    CAST(TO_CHAR(full_date, 'YYYYMMDD') AS INT) AS date_key,
    full_date,
    YEAR(full_date) AS year,
    QUARTER(full_date) AS quarter,
    MONTH(full_date) AS month_number,
    TO_CHAR(full_date, 'MMMM') AS month_name,
    DAYOFWEEKISO(full_date) AS day_of_week,
    TO_CHAR(full_date, 'DY') AS day_name,
    (DAYOFWEEKISO(full_date) IN (6, 7)) AS is_weekend
FROM dates
