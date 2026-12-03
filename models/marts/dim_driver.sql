-- Read driver data from stg_drivers and generate an integer surrogate key.
-- Keep all driver records, including inactive drivers.

SELECT
    CAST(ROW_NUMBER() OVER (
        ORDER BY driver_id
    ) AS INT) AS driver_key,
    driver_id,
    driver_name,
    vehicle_type,
    region,
    hire_date,
    driver_status
FROM {{ ref('stg_drivers') }}
