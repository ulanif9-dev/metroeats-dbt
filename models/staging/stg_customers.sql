-- Read raw.customers and cast the ID and signup date.
-- Keep ZIP codes as text to preserve leading zeros and keep missing contact values as NULL.
-- Retain all customer records without merging possible duplicates.
SELECT
    CAST(customer_id AS INT) AS customer_id,
    first_name,
    last_name,
    email,
    phone,
    zip,
    city,
    state,
    loyalty_tier,
    CAST(signup_date AS DATE) AS signup_date
FROM {{ source('raw', 'customers') }}
