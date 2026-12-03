-- Read menu item data from stg_menu_items and generate a surrogate key.
-- Group menu items into three price tiers using fixed price thresholds.
-- Keep the menu restaurant ID to preserve the original menu ownership.

SELECT
    CAST(ROW_NUMBER() OVER (
        ORDER BY item_id
    ) AS INT) AS menu_item_key,
    item_id,
    menu_restaurant_id,
    item_name,
    item_category,
    base_price,
    CASE
        WHEN base_price < 10 THEN 'Low'
        WHEN base_price < 20 THEN 'Mid'
        WHEN base_price >= 20 THEN 'High'
        ELSE NULL
    END AS price_tier
FROM {{ ref('stg_menu_items') }}
