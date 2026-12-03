-- Build one row per order line from int_order_lines.
-- Match customer and restaurant versions based on the order time.
-- Use LEFT JOIN to keep order lines with missing dimension keys.
-- Keep line-level amounts and data quality flags.

SELECT
    CAST(ROW_NUMBER() OVER (
        ORDER BY o.order_id, o.line_number
    ) AS INT) AS order_line_key,
    o.order_id,
    o.line_number,
    c.customer_key,
    r.restaurant_key,
    m.menu_item_key,
    d.driver_key,
    dt.date_key,
    o.order_status,
    o.payment_method,
    o.quantity,
    o.unit_price,
    o.gross_amount,
    o.discount_amount,
    o.net_amount,
    o.is_suspect_quantity,
    o.is_restaurant_mismatch
FROM {{ ref('int_order_lines') }} AS o
LEFT JOIN {{ ref('dim_customer') }} AS c
    ON o.customer_id = c.customer_id
    AND o.order_datetime >= c.valid_from
    AND o.order_datetime < c.valid_to
LEFT JOIN {{ ref('dim_restaurant') }} AS r
    ON o.order_restaurant_id = r.restaurant_id
    AND o.order_datetime >= r.valid_from
    AND o.order_datetime < r.valid_to
LEFT JOIN {{ ref('dim_menu_item') }} AS m
    ON o.item_id = m.item_id
LEFT JOIN {{ ref('dim_driver') }} AS d
    ON o.driver_id = d.driver_id
LEFT JOIN {{ ref('dim_date') }} AS dt
    ON CAST(o.order_datetime AS DATE) = dt.full_date
