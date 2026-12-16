# MetroEats Analytics Pipeline (dbt + Snowflake + Power BI)

ALY 6600 Final Project. This repository turns the MetroEats food delivery export into a tested star schema in Snowflake with dbt, and a Power BI dashboard reads that star schema. The project was built over four milestones: profiling and normalization (M1), analytical SQL and schema comparison (M2), star schema, dbt pipeline and SCD Type 2 (M3), and the dashboard and presentation (M4).

![MetroEats dashboard](docs/dashboard.png)

## Contents

1. [Project overview](#1-project-overview)
2. [Data sources](#2-data-sources)
3. [Dimensional model](#3-dimensional-model)
4. [SCD decisions](#4-scd-decisions)
5. [dbt pipeline and DAG](#5-dbt-pipeline-and-dag)
6. [Testing strategy](#6-testing-strategy)
7. [Dashboard](#7-dashboard)
8. [Assumptions and limitations](#8-assumptions-and-limitations)
9. [Setup instructions](#9-setup-instructions)
10. [Repository structure](#10-repository-structure)
11. [References](#11-references)

## 1. Project overview

MetroEats is a food delivery marketplace. The business process in this project is customers placing food delivery orders. The goal is a data warehouse that answers four business questions correctly, even though the raw export has grain problems and data quality issues:

| # | Business question | Where it is answered |
| --- | --- | --- |
| Q1 | Is delivered revenue stable month to month? | Dashboard view 1 |
| Q2 | Do higher loyalty tiers spend more per order? | Dashboard view 2 (uses SCD Type 2) |
| Q3 | Is the cancellation rate improving? | Dashboard view 3 |
| Q4 | Which restaurants bring in the most delivered revenue? | Dashboard view 4 |

Three findings from profiling in M1 drove most of the design decisions:

- **The orders file has one row per order line.** It holds 5,011 lines for 2,600 orders, and 1,579 orders have more than one line. If each row is counted as an order, or the order-level tip is summed on every line, the results are wrong. This is the reason the model has two fact tables.
- **4,883 of 5,011 lines (97%) have a menu item from a different restaurant** than the restaurant on the order. So revenue "by restaurant" or "by cuisine" describes the restaurant that received the order. It does not describe the food that was bought. These lines are kept and flagged.
- **62 lines have quantity = 99**, and they hold 46.82% of the raw line value. They could be bulk orders or entry errors. They are flagged and left out of revenue measures, but they stay in the data.

## 2. Data sources

Five CSV files from the course `final_project.zip` are stored in `data/raw/` and are loaded as is (no cleaning) into `METROEATS.RAW`. The dataset was provided for ALY 6600 coursework at Northeastern University and is included only so the pipeline can be reproduced.

| Raw table | Rows | Grain | Notes |
| --- | --- | --- | --- |
| `CUSTOMERS` | 200 | one customer | `loyalty_tier` holds only the current tier |
| `DRIVERS` | 30 | one driver | clean |
| `MENU_ITEMS` | 150 | one menu item | `restaurant_id` here is the restaurant that owns the item |
| `RESTAURANTS` | 42 | one restaurant | name casing and spacing vary; two pairs of restaurants share a name after cleaning |
| `ORDERS` | 5,011 | one order line | 2,600 distinct orders; carries nine copied descriptive columns; `order_status` has five spellings |

Order dates run from 2024-01-01 to 2025-02-04 (401 days). February 2025 has only 4 days of data.

## 3. Dimensional model

The model follows the four-step Kimball method: business process, grain, dimensions, facts (Kimball & Ross, 2013).

**Grain**

- `fct_order_lines`: one row per order line, meaning one menu item in one order (5,008 rows after removing 3 exact duplicates).
- `fct_orders`: one row per order (2,600 rows).

Two fact tables are needed because the measures sit at two different grains. The tip and the order count belong to the order. Quantity and line revenue belong to the line. If the tip is stored on every line, tip totals are overstated. If lines are counted as orders, order counts are overstated. In M2, a plain `COUNT(*)` put one restaurant in first place with a wrong 22.5% share.

**Star schema**

```
                     dim_menu_item
                           |
   dim_customer ---- fct_order_lines ---- dim_restaurant
        |             (line grain)              |
        |                  |                    |
   dim_date ---------------+------------- dim_driver
        |                                       |
        +-------------- fct_orders -------------+
                       (order grain)
```

Both facts share four conformed dimensions (`dim_customer`, `dim_restaurant`, `dim_driver`, `dim_date`). Only `fct_order_lines` links to `dim_menu_item`. The two facts are not joined to each other. They are compared through the shared dimensions.

| Table | Key | Main attributes or measures |
| --- | --- | --- |
| `dim_customer` | `customer_key` (surrogate, one per version) | customer_id, name, email, phone, zip, city, state, loyalty_tier, signup_date, valid_from, valid_to, is_current |
| `dim_restaurant` | `restaurant_key` (surrogate, one per version) | restaurant_id, restaurant_name, cuisine, city, state, zip, commission_rate, is_active, valid_from, valid_to, is_current |
| `dim_menu_item` | `menu_item_key` | item_id, menu_restaurant_id, item_name, item_category, base_price, price_tier (Low < $10, Mid < $20, High >= $20) |
| `dim_driver` | `driver_key` | driver_id, driver_name, vehicle_type, region, hire_date, driver_status |
| `dim_date` | `date_key` (YYYYMMDD) | full_date, year, quarter, month_number, month_name, day_of_week (ISO), day_name, is_weekend |
| `fct_order_lines` | `order_line_key` | quantity, unit_price, gross_amount, discount_amount, net_amount, is_suspect_quantity, is_restaurant_mismatch |
| `fct_orders` | `order_id` | order_gross_amount, order_discount_amount, order_net_amount, tip_amount |

Degenerate dimensions kept on the facts: `order_id`, `line_number`, `order_status`, `payment_method`. Quantity and the amount columns are additive. `unit_price` is not additive, so it is only used for checks.

## 4. SCD decisions

| Dimension | Attribute | Type | Reason |
| --- | --- | --- | --- |
| `dim_customer` | `loyalty_tier` | **Type 2** | Spending must be compared by the tier the customer had at the time of the order. In M2 (Q6), loyalty tier did not match spending patterns, and the raw file only stores the current tier. With Type 1, an upgrade from Bronze to Silver would move all past Bronze orders into Silver and distort Q2. |
| `dim_restaurant` | `commission_rate` | **Type 2** | Platform revenue is order value times the commission rate that applied at that time. With Type 1, a rate change from 0.12 to 0.15 would change all historical platform revenue, and there would be no record of the change. |
| `dim_customer` | name, email, phone, zip, city, state | Type 1 | These changes are corrections and contact updates. No question in this project analyzes them over time. Regional analysis uses the restaurant location instead of the customer address. |
| `dim_restaurant` | name, cuisine, city, state, zip, is_active | Type 1 | Name and cuisine fixes are corrections, and the dashboard always shows the latest label. |
| `dim_menu_item`, `dim_driver` | all descriptive attributes | Type 1 | No historical question needs them. |
| all | natural IDs, `signup_date`, `hire_date`, every `dim_date` attribute | Type 0 | These values never change. |

**How Type 2 is built**

- dbt snapshots (`customers_snapshot`, `restaurants_snapshot`) use the `check` strategy on `loyalty_tier` and `commission_rate` only, so a change in any other column does not create a new version (dbt Labs, n.d.). The source tables have no reliable `updated_at` column, so the `timestamp` strategy cannot be used.
- `dim_customer` and `dim_restaurant` give each version an integer surrogate key. The first version starts on 1900-01-01 so that orders placed before the first snapshot still find a version, and the current version ends on 9999-12-31.
- Type 1 attributes are taken from staging, so every version shows the latest name or address.
- Facts pick the version that was valid at order time: `order_datetime >= valid_from AND order_datetime < valid_to`.

**Evidence.** Two changes were simulated in the raw tables after the first snapshot run: customer 1 (Max Nguyen) moved from Bronze to Silver, and restaurant 40 (Leafy Co #5) moved from a 0.12 to a 0.15 commission rate. Each now has a closed row and a current row. All 2,600 orders match exactly one customer version and one restaurant version. Customer 1's 10 orders keep Bronze, and restaurant 40's 89 orders keep 0.12.

## 5. dbt pipeline and DAG

The project runs as dbt Projects on Snowflake (Snowflake Inc., n.d.). It reads `METROEATS.RAW` and builds into `METROEATS.DBT_DEV`. All marts are built only with `ref()`.

```
5 raw sources
   -> staging (5 views)
   -> intermediate (2 views)
   -> snapshots (2 SCD Type 2 tables)
   -> marts (5 dimensions + 2 facts, tables)
```

The DAG has 21 nodes: 5 sources, 5 staging models, 2 intermediate models, 2 snapshots, 5 dimensions and 2 facts. A full `dbt build` gives `PASS=24 WARN=0 ERROR=0` (2 snapshots, 14 models, 8 tests).

| Layer | Models | Materialization | What it does and why |
| --- | --- | --- | --- |
| staging | `stg_customers`, `stg_drivers`, `stg_menu_items`, `stg_orders`, `stg_restaurants` | view | One model per source. Casts types, renames columns (`restaurant_id` becomes `order_restaurant_id` or `menu_restaurant_id` so the two meanings stay separate), keeps ZIP codes as text, standardizes `order_status` (`INITCAP`) and `payment_method` (`LOWER`), trims and recases restaurant names, and drops the nine copied descriptive columns from orders because the master tables are the source of truth. No rows are removed here. |
| intermediate | `int_order_lines` | view | Removes exact duplicate rows, assigns a stable `line_number` within each order (the pair `order_id, item_id` is not unique), joins the menu owner, and adds `is_suspect_quantity`, `is_restaurant_mismatch` and `net_amount`. |
| intermediate | `int_orders` | view | Rolls lines up to one row per order and takes one tip per order from staging, so the tip is not double counted. Order discount and net amount stay NULL when any line discount is unknown. |
| snapshots | `customers_snapshot`, `restaurants_snapshot` | snapshot table | SCD Type 2 history (section 4). |
| marts | `dim_*`, `fct_order_lines`, `fct_orders` | table | The star schema. Built as tables because the dashboard queries them many times. |

## 6. Testing strategy

Each test checks one way the dashboard could show a wrong number. Annotations sit next to each test in `models/marts/_marts.yml` and at the top of the custom SQL test. All 8 tests pass.

| # | Type | Model and column | What a failure would break |
| --- | --- | --- | --- |
| 1 | unique | `fct_order_lines.order_line_key` | The same line would be counted twice, inflating quantity and revenue (5,008 keys expected). |
| 2 | unique | `fct_orders.order_id` | An order would be counted twice and its tip added twice (2,600 orders expected). |
| 3 | unique | `int_orders.order_id` | Conflicting order details would split one order into several rows before it reaches the mart. |
| 4 | not_null | `fct_order_lines.customer_key` | Lines with no customer version would drop out of every loyalty tier view (Q2). |
| 5 | not_null | `fct_order_lines.is_restaurant_mismatch` | Unknown flags would understate the 97% mismatch rate shown on the dashboard. |
| 6 | accepted_values | `fct_order_lines.order_status` in (`Delivered`, `Cancelled`) | A spelling the staging layer missed would fall out of delivered revenue and distort the cancellation rate (Q3). |
| 7 | relationships | `fct_orders.date_key` to `dim_date.date_key` | Orders outside the date dimension would vanish from monthly trends (Q1, Q3). |
| 8 | custom SQL | `tests/assert_one_current_version_per_customer.sql` | A customer with zero or two current versions would be missed or double counted in current-tier counts. Built-in generic tests cannot check this SCD rule. |

**Choices behind the test set**

- `unique` tests protect the two grains, because grain errors were the most frequent problem in M2.
- `discount_amount` and `net_amount` have no `not_null` test on purpose. A NULL here means the discount is unknown, and this is a documented business state. Replacing it with 0 would overstate net revenue.
- `accepted_values` runs on the cleaned values after `INITCAP`, so the test checks that the staging fix works. On raw values, the same test would only show that the raw data is inconsistent.
- Gaps are listed in section 8.

## 7. Dashboard

Built in Power BI Desktop. The repository holds `dashboard/MetroEats_M4_Dashboard.pbit`, a Power BI template with the model, measures and report but no data. It connects to Snowflake in Import mode and loads only the seven mart tables from `METROEATS.DBT_DEV`. It does not read the raw tables.

**Model in Power BI.** Nine many-to-one relationships, single direction, from each dimension to the facts on the surrogate keys (`customer_key`, `restaurant_key`, `driver_key`, `menu_item_key`, `date_key`). The two facts are not related to each other, so there are no ambiguous filter paths. `customer_key` points to a customer version, so filtering by loyalty tier uses the tier at the time of the order.

**Layout**

- KPI cards: Delivered Revenue ($86,161), Avg Order Value ($37.61), Mismatch Rate (97.4%), Delivered Orders (2,303 of 2,600), Cancellation Rate (11.4%).
- Interactive filters on dimension attributes: **Year Month** (`dim_date`) and **Loyalty Tier** (`dim_customer`).
- Q1 line chart: delivered revenue by month. The title flags February 2025 as a 4-day partial month.
- Q2 column chart: average order value by loyalty tier at time of order, ordered Bronze, Silver, Gold.
- Q3 line chart: cancellation rate by month, with the same partial-month note.
- Q4 bar chart: top 10 restaurants by delivered revenue (Top N filter). Labels include the restaurant ID because two pairs of restaurants share a name.
- Each chart has a one-sentence takeaway as its subtitle, so the four views read as one story. Revenue is stable (Q1), but loyalty tier is a weak proxy for customer value (Q2). Cancellations went back up at the end of 2024 (Q3), and revenue is spread across many restaurants (Q4).

**Measures (DAX)**

```DAX
Delivered Revenue =
CALCULATE(
    SUM(FCT_ORDER_LINES[GROSS_AMOUNT]),
    FCT_ORDER_LINES[ORDER_STATUS] = "Delivered",
    FCT_ORDER_LINES[IS_SUSPECT_QUANTITY] = FALSE()
)

Delivered Orders =
CALCULATE(COUNTROWS(FCT_ORDERS), FCT_ORDERS[ORDER_STATUS] = "Delivered")

Avg Order Value =
AVERAGEX(VALUES(FCT_ORDER_LINES[ORDER_ID]), [Delivered Revenue])

Cancellation Rate =
DIVIDE(
    CALCULATE(COUNTROWS(FCT_ORDERS), FCT_ORDERS[ORDER_STATUS] = "Cancelled"),
    COUNTROWS(FCT_ORDERS)
)

Mismatch Rate =
DIVIDE(
    CALCULATE(COUNTROWS(FCT_ORDER_LINES), FCT_ORDER_LINES[IS_RESTAURANT_MISMATCH] = TRUE()),
    COUNTROWS(FCT_ORDER_LINES)
)
```

Order counts come from `fct_orders` (order grain) and revenue comes from `fct_order_lines` (line grain). Two text measures, `Revenue Display` and `Orders Display` (`FORMAT` of the measures above), exist only so the KPI card shows full numbers instead of "86.2K". `Avg Order Value` averages only over orders that have delivered revenue, so it uses 2,291 orders instead of 2,303. Twelve delivered orders contain only suspect quantity lines and have no revenue. For this reason, $86,161 divided by 2,303 ($37.41) does not equal the card value ($37.61). Report-only calculated columns: `DIM_DATE[Year Month]`, `DIM_RESTAURANT[Restaurant Label]`, `DIM_CUSTOMER[Tier Order]` and `DIM_CUSTOMER[Loyalty Tier]` (a copy of `loyalty_tier` sorted by `Tier Order`).

**Highlighted insight.** Loyalty tier is not a good proxy for customer value. Revenue per customer is order frequency multiplied by average order value (AOV), and Gold does not lead on either driver. Gold's AOV is $37.91, lower than Silver's $38.69, and Gold has the lowest order frequency at 11.20 orders per customer. Bronze has the lowest AOV ($36.11) but the highest frequency (11.63). The higher frequency balances the lower AOV, so Bronze ($420 per customer) is close to Gold ($425). Silver is the highest-value segment at $446. The starting hypothesis was that Gold customers order more often. The data does not support it. The differences between tiers are also not statistically significant. A one-way ANOVA gives p = 0.13 for order value across the 2,291 orders and p = 0.62 for revenue per customer across the 200 customers, and a Kruskal-Wallis test, which does not assume normal data, leads to the same conclusion. The data gives no evidence that the tier label separates high-value customers from low-value ones.

| Tier | Customers | Orders per customer | Avg order value | Revenue per customer |
| --- | --- | --- | --- | --- |
| Silver | 72 | 11.53 | $38.69 | $446 |
| Gold | 64 | 11.20 | $37.91 | $425 |
| Bronze | 64 | 11.63 | $36.11 | $420 |

*Delivered orders only, suspect quantity lines excluded; tier at time of order.*

**Business implication.** MetroEats should review how tiers are assigned before it spends more on Gold benefits, because the current rules do not separate high-value customers from the rest. The next step is a controlled test. One Gold-only benefit, such as free delivery above a basket threshold, goes to a test group, a control group gets nothing new, and the two groups are compared on AOV and order frequency.

**Limitations of this insight.** A non-significant result does not prove that the tiers are equal. With 64 to 72 customers per tier, the test has little power to detect a gap as small as 6% in revenue per customer. The tier history is also simulated. For these reasons, this result is a starting point for more analysis and should not be read as a final conclusion.

## 8. Assumptions and limitations

**Assumptions**

- Delivered revenue = gross line amount of `Delivered` lines, excluding the 62 suspect quantity lines. Gross is used because net is NULL whenever a discount is unknown.
- Revenue is credited to the restaurant on the order, even when the menu item belongs to another restaurant.
- A NULL discount means the discount is unknown. It does not mean zero discount. A NULL tip stays NULL.
- After `INITCAP`, every order status is either `Delivered` or `Cancelled` (test 6 confirms this). Cancelled orders stay in the facts, but they do not count as revenue.
- Customer and restaurant Type 1 attributes show their latest values on every version.

**Limitations and their consequences**

| Limitation | Consequence |
| --- | --- |
| 97% of lines have a menu item from another restaurant. | Revenue by restaurant or cuisine (Q4) describes which restaurant received the order. It does not describe what was sold. A menu-level or cuisine-level conclusion is not reliable until the source system explains the mismatch. |
| The 62 quantity = 99 lines are excluded from revenue but not resolved. | If they are real bulk orders, delivered revenue is understated by a large amount (they hold 46.82% of raw line value). |
| SCD Type 2 history is simulated, and both changes happened after the last order. | No real order falls into a second version, so Q2 shows the mechanism but not a real tier migration effect. Only customer 1 changed tier, so a current-tier view would differ from the tier-at-order-time view by that one customer's 10 orders. |
| February 2025 has only 4 days. | Monthly trends show a false drop in revenue and a noisy cancellation rate for that month. The dashboard titles show this note. A stakeholder should ignore that point or remove it with the Year Month slicer. |
| `dim_date` is generated for a fixed 401 days from 2024-01-01. | New orders after 2025-02-04 would receive no `date_key`. Test 7 would fail, and monthly views would undercount until the date range is extended. |
| Surrogate keys come from `ROW_NUMBER()` on each full rebuild. | Keys are not stable across rebuilds. This is fine while facts are rebuilt in the same run, but any external system that stored old keys would break. |
| Snowflake records primary and foreign keys but does not enforce them. | Integrity depends on the dbt tests, and tests only run during `dbt build`. |
| Only `date_key` has a relationships test; only the customer key on the line fact has a `not_null` test. | A missing `restaurant_key` or `driver_key` (possible because facts use LEFT JOIN) would not fail the build, and those rows would drop out of restaurant views without any warning. Adding `not_null` and `relationships` tests on every fact key is the next fix. |
| Everything is a full rebuild. | This works at about 5,000 rows. With 100 times more data, `fct_order_lines` should become an incremental model loaded with a MERGE on `order_line_key`, clustered by order date, with snapshots on a schedule. |
| The KPI card uses two text measures for display. | They cannot be used in calculations; any new visual must use the numeric measures. |

## 9. Setup instructions

**Prerequisites**

- A Snowflake account and a role that can create a database (this project used `ACCOUNTADMIN`).
- The five CSV files in `data/raw/` (customers, drivers, menu_items, restaurants, orders).
- Power BI Desktop (Windows) for the dashboard.

**Step 1. Create the Snowflake objects**

```sql
CREATE WAREHOUSE IF NOT EXISTS COMPUTE_WH WITH WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60;
CREATE DATABASE IF NOT EXISTS METROEATS;
CREATE SCHEMA IF NOT EXISTS METROEATS.RAW;
CREATE SCHEMA IF NOT EXISTS METROEATS.DBT_DEV;
```

**Step 2. Load the raw data**

Load each CSV from `data/raw/` into `METROEATS.RAW` with the Snowsight load wizard, using the file header for column names. Name the tables `CUSTOMERS`, `DRIVERS`, `MENU_ITEMS`, `RESTAURANTS` and `ORDERS`. Set every ZIP column to text (`VARCHAR`) so leading zeros are kept. Then check the counts:

```sql
SELECT 'CUSTOMERS' AS t, COUNT(*) FROM METROEATS.RAW.CUSTOMERS   -- 200
UNION ALL SELECT 'DRIVERS', COUNT(*) FROM METROEATS.RAW.DRIVERS     -- 30
UNION ALL SELECT 'MENU_ITEMS', COUNT(*) FROM METROEATS.RAW.MENU_ITEMS -- 150
UNION ALL SELECT 'RESTAURANTS', COUNT(*) FROM METROEATS.RAW.RESTAURANTS -- 42
UNION ALL SELECT 'ORDERS', COUNT(*) FROM METROEATS.RAW.ORDERS;     -- 5011
```

**Step 3. Open the dbt project**

- *Option A, dbt Projects on Snowflake (used for this project):* in Snowsight, create a dbt project workspace from this Git repository (or upload the repository files). `dbt_projects_profiles.yml` already points to `METROEATS.DBT_DEV` with `COMPUTE_WH` and `ACCOUNTADMIN`. Change the role or warehouse there if yours are different. The dbt run controls (Build, Run, Test) are in the panel at the bottom of the workspace. If the panel is closed, open it with the panel button in the bottom-left corner.
- *Option B, dbt Core on your computer:* run `python -m pip install dbt-snowflake`, then create `~/.dbt/profiles.yml`:

```yaml
metroeats:
  target: dev
  outputs:
    dev:
      type: snowflake
      account: <orgname>-<accountname>
      user: <your login name>
      authenticator: externalbrowser   # or password: <your password>
      role: ACCOUNTADMIN
      warehouse: COMPUTE_WH
      database: METROEATS
      schema: DBT_DEV
      threads: 8
```

**Step 4. Build and test**

```bash
dbt build
```

Expected result: `PASS=24 WARN=0 ERROR=0`.

**Step 5. Reproduce the SCD Type 2 history (optional)**

```sql
UPDATE METROEATS.RAW.CUSTOMERS   SET LOYALTY_TIER = 'Silver' WHERE CUSTOMER_ID = 1;
UPDATE METROEATS.RAW.RESTAURANTS SET COMMISSION_RATE = 0.15  WHERE RESTAURANT_ID = 40;
```

Run `dbt build` again, then check that customer 1 now has two versions:

```sql
SELECT customer_id, loyalty_tier, valid_from, valid_to, is_current
FROM METROEATS.DBT_DEV.DIM_CUSTOMER
WHERE customer_id = 1;
```

**Step 6. Open the dashboard**

Open `dashboard/MetroEats_M4_Dashboard.pbit` in Power BI Desktop. The template still points to the original Snowflake account, so cancel the sign-in prompt, go to Transform data > Data source settings > Change Source, and enter your own server `<orgname>-<accountname>.snowflakecomputing.com` and the warehouse `COMPUTE_WH`. Sign in and select Refresh. The template then loads the mart tables from `METROEATS.DBT_DEV`. To rebuild it from scratch: Get data > Snowflake > Import, then load the seven tables in `METROEATS.DBT_DEV` (five `DIM_` and two `FCT_` tables) and recreate the relationships and measures in section 7.

## 10. Repository structure

```
metroeats-dbt/
├── dbt_project.yml
├── dbt_projects_profiles.yml
├── packages.yml
├── dashboard/
│   └── MetroEats_M4_Dashboard.pbit
├── data/
│   └── raw/            customers, drivers, menu_items, restaurants, orders (.csv)
├── docs/
│   └── dashboard.png
├── models/
│   ├── staging/        _sources.yml + 5 stg_ models
│   ├── intermediate/   int_order_lines.sql, int_orders.sql
│   └── marts/          _marts.yml + 5 dim_ and 2 fct_ models
├── snapshots/          customers_snapshot.sql, restaurants_snapshot.sql
└── tests/              assert_one_current_version_per_customer.sql
```

## 11. References

dbt Labs. (n.d.). *Add snapshots to your DAG*. dbt Developer Hub. https://docs.getdbt.com/docs/build/snapshots

Kimball, R., & Ross, M. (2013). *The data warehouse toolkit: The definitive guide to dimensional modeling* (3rd ed.). Wiley.

Snowflake Inc. (n.d.). *dbt Projects on Snowflake*. Snowflake Documentation. https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake
