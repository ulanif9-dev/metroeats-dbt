-- Aggregate int_order_lines to one row per order.
-- Keep discount and net amounts as NULL if any line has a missing value.
-- Get one tip amount per order from stg_orders to avoid double counting.
-- Keep both delivered and cancelled orders.

WITH order_totals AS (
    SELECT
        order_id,
        order_datetime,
        customer_id,
        order_restaurant_id,
        driver_id,
        order_status,
        payment_method,
        SUM(gross_amount) AS order_gross_amount,
        CASE
            WHEN COUNT(discount_amount) = COUNT(*)
                THEN SUM(discount_amount)
            ELSE NULL
        END AS order_discount_amount,
        CASE
            WHEN COUNT(net_amount) = COUNT(*)
                THEN SUM(net_amount)
            ELSE NULL
        END AS order_net_amount
    FROM {{ ref('int_order_lines') }}
    GROUP BY
        order_id,
        order_datetime,
        customer_id,
        order_restaurant_id,
        driver_id,
        order_status,
        payment_method
),

order_tips AS (
    SELECT
        order_id,
        MAX(tip_amount) AS tip_amount
    FROM {{ ref('stg_orders') }}
    GROUP BY order_id
)

SELECT
    o.order_id,
    o.order_datetime,
    o.customer_id,
    o.order_restaurant_id,
    o.driver_id,
    o.order_status,
    o.payment_method,
    o.order_gross_amount,
    o.order_discount_amount,
    o.order_net_amount,
    t.tip_amount
FROM order_totals AS o
LEFT JOIN order_tips AS t
    ON o.order_id = t.order_id
