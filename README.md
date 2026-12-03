# MetroEats dbt Project

ALY 6600 Final Project Milestone 3. This dbt project turns the MetroEats food delivery export into a star schema in Snowflake. It runs as a dbt Projects on Snowflake workspace, reads `METROEATS.RAW` and builds into `METROEATS.DBT_DEV`.

## Layers

| Layer | Models | Materialization |
| --- | --- | --- |
| staging | stg_customers, stg_drivers, stg_menu_items, stg_orders, stg_restaurants | view |
| intermediate | int_order_lines, int_orders | view |
| snapshots | customers_snapshot (loyalty_tier), restaurants_snapshot (commission_rate) | SCD Type 2, check strategy |
| marts | dim_customer, dim_restaurant, dim_menu_item, dim_driver, dim_date, fct_order_lines, fct_orders | table |

Tests: eight tests in `models/marts/_marts.yml` and `tests/assert_one_current_version_per_customer.sql`.

## Run

`dbt build` runs the snapshots, models and tests in DAG order.

## Note on SCD Type 2 history

The snapshot history comes from two simulated changes made in the raw tables after the first snapshot run: customer 1 moved from Bronze to Silver, and restaurant 40 moved from a 0.12 to a 0.15 commission rate.
