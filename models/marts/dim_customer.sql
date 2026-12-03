-- Read membership history from customers_snapshot and current details from stg_customers.
-- Set the first version to start on 1900-01-01 so earlier orders can find a customer version.
-- Keep loyalty tier history while using the latest values for Type 1 attributes.
-- Generate an integer surrogate key for each customer version.

WITH customer_history AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY dbt_valid_from
        ) AS version_number
    FROM {{ ref('customers_snapshot') }}
),

customer_versions AS (
    SELECT
        s.customer_id,
        c.first_name,
        c.last_name,
        c.email,
        c.phone,
        c.zip,
        c.city,
        c.state,
        s.loyalty_tier,
        c.signup_date,
        CASE
            WHEN s.version_number = 1
                THEN '1900-01-01'::TIMESTAMP_NTZ
            ELSE s.dbt_valid_from
        END AS valid_from,
        s.dbt_valid_to AS valid_to,
        (s.dbt_valid_to = '9999-12-31'::TIMESTAMP_NTZ)
            AS is_current
    FROM customer_history AS s
    LEFT JOIN {{ ref('stg_customers') }} AS c
        ON s.customer_id = c.customer_id
)

SELECT
    CAST(ROW_NUMBER() OVER (
        ORDER BY customer_id, valid_from
    ) AS INT) AS customer_key,
    *
FROM customer_versions
