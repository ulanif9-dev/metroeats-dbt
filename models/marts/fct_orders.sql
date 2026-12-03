-- Build one row per order from int_orders.
-- Match customer and restaurant versions based on the order time.
-- Use LEFT JOIN to keep orders with missing dimension keys.
-- Keep order-level amounts and one tip amount per order.

SELECT
    o.order_id,
    c.customer_key,
    r.restaurant_key,
    d.driver_key,
    dt.date_key,
    o.order_status,
    o.payment_method,
    o.order_gross_amount,
    o.order_discount_amount,
    o.order_net_amount,
    o.tip_amount
FROM {{ ref('int_orders') }} AS o
LEFT JOIN {{ ref('dim_customer') }} AS c
    ON o.customer_id = c.customer_id
    AND o.order_datetime >= c.valid_from
    AND o.order_datetime < c.valid_to
LEFT JOIN {{ ref('dim_restaurant') }} AS r
    ON o.order_restaurant_id = r.restaurant_id
    AND o.order_datetime >= r.valid_from
    AND o.order_datetime < r.valid_to
LEFT JOIN {{ ref('dim_driver') }} AS d
    ON o.driver_id = d.driver_id
LEFT JOIN {{ ref('dim_date') }} AS dt
    ON CAST(o.order_datetime AS DATE) = dt.full_date
