-- Read raw.drivers and cast the ID and hire date.
-- Rename status to driver_status and keep the original values because the data is clean.
SELECT
    CAST(driver_id AS INT) AS driver_id,
    driver_name,
    vehicle_type,
    region,
    CAST(hire_date AS DATE) AS hire_date,
    status AS driver_status
FROM {{ source('raw', 'drivers') }}
