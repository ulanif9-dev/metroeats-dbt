-- Read commission history from restaurants_snapshot and current details from stg_restaurants.
-- Set the first version to start on 1900-01-01 so earlier orders can find a restaurant version.
-- Keep commission rate history while using the latest values for Type 1 attributes.
-- Generate an integer surrogate key for each restaurant version.

WITH restaurant_history AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY restaurant_id
            ORDER BY dbt_valid_from
        ) AS version_number
    FROM {{ ref('restaurants_snapshot') }}
),

restaurant_versions AS (
    SELECT
        s.restaurant_id,
        r.restaurant_name,
        r.cuisine,
        r.city,
        r.state,
        r.zip,
        s.commission_rate,
        r.is_active,
        CASE
            WHEN s.version_number = 1
                THEN '1900-01-01'::TIMESTAMP_NTZ
            ELSE s.dbt_valid_from
        END AS valid_from,
        s.dbt_valid_to AS valid_to,
        (s.dbt_valid_to = '9999-12-31'::TIMESTAMP_NTZ)
            AS is_current
    FROM restaurant_history AS s
    LEFT JOIN {{ ref('stg_restaurants') }} AS r
        ON s.restaurant_id = r.restaurant_id
)

SELECT
    CAST(ROW_NUMBER() OVER (
        ORDER BY restaurant_id, valid_from
    ) AS INT) AS restaurant_key,
    *
FROM restaurant_versions
