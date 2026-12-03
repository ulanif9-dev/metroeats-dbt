-- Remove exact duplicate rows and assign a consistent line number within each order.
-- Flag suspect quantities and mismatches between order and menu restaurants.
-- Preserve unknown values in restaurant comparisons and net amount calculations.
-- Exclude tip_amount because tips are not part of item-level revenue.

WITH deduped AS (
    SELECT DISTINCT *
    FROM {{ ref('stg_orders') }}
),

numbered AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY item_id ASC,
                     quantity ASC,
                     discount_amount ASC NULLS LAST
        ) AS line_number
    FROM deduped
)

SELECT
    n.order_id,
    n.line_number,
    n.order_datetime,
    n.customer_id,
    n.order_restaurant_id,
    n.driver_id,
    n.item_id,
    n.quantity,
    n.unit_price,
    n.gross_amount,
    n.discount_amount,
    n.payment_method,
    n.order_status,
    m.menu_restaurant_id,
    CASE
        WHEN n.quantity = 99 THEN TRUE
        ELSE FALSE
    END AS is_suspect_quantity,
    (n.order_restaurant_id <> m.menu_restaurant_id)
        AS is_restaurant_mismatch,
    n.gross_amount - n.discount_amount AS net_amount
FROM numbered AS n
LEFT JOIN {{ ref('stg_menu_items') }} AS m
    ON n.item_id = m.item_id
