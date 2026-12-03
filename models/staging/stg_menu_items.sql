-- Read raw.menu_items and cast IDs and prices to the required types.
-- Rename restaurant_id to menu_restaurant_id to distinguish it from the order restaurant.
-- Keep all menu items and their original category values because the data is clean.
SELECT
    CAST(item_id AS INT) AS item_id,
    CAST(restaurant_id AS INT) AS menu_restaurant_id,
    item_name,
    item_category,
    CAST(base_price AS NUMBER(10,2)) AS base_price
FROM {{ source('raw', 'menu_items') }}
