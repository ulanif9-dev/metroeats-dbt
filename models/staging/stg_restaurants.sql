-- Read raw.restaurants, trim restaurant names and standardize their capitalization.
-- Capitalize lowercase cuisine values only, so existing values such as BBQ stay unchanged.
-- Cast the ID, commission rate and active status to the required types.
-- Keep all restaurant IDs because matching names alone do not confirm duplicates.
SELECT
    CAST(restaurant_id AS INT) AS restaurant_id,
    INITCAP(TRIM(restaurant_name), ' ') AS restaurant_name,
    CASE
        WHEN cuisine = LOWER(cuisine) THEN INITCAP(cuisine)
        ELSE cuisine
    END AS cuisine,
    city,
    state,
    zip,
    CAST(commission_rate AS NUMBER(5,4)) AS commission_rate,
    CAST(is_active AS BOOLEAN) AS is_active
FROM {{ source('raw', 'restaurants') }}
