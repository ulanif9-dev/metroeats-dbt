-- Read raw.orders, cast IDs, quantities, timestamps and amounts, and rename columns to match the target schema.
-- Standardize order status and payment method values.
-- Drop nine copied descriptive columns because the master tables are the source of truth.
-- Preserve NULLs and all order lines; leave deduplication and calculations to the intermediate layer.
SELECT
    CAST(order_id AS INT) AS order_id,
    CAST(order_datetime AS TIMESTAMP_NTZ) AS order_datetime,
    CAST(customer_id AS INT) AS customer_id,
    CAST(restaurant_id AS INT) AS order_restaurant_id,
    CAST(driver_id AS INT) AS driver_id,
    CAST(item_id AS INT) AS item_id,
    CAST(unit_price AS NUMBER(10,2)) AS unit_price,
    CAST(quantity AS INT) AS quantity,
    CAST(line_total AS NUMBER(10,2)) AS gross_amount,
    CAST(discount AS NUMBER(10,2)) AS discount_amount,
    CAST(tip AS NUMBER(10,2)) AS tip_amount,
    LOWER(payment_method) AS payment_method,
    INITCAP(order_status) AS order_status
FROM {{ source('raw', 'orders') }}
