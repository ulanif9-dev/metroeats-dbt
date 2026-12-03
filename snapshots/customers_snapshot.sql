-- Read customer data from stg_customers.
-- Track only loyalty_tier changes to preserve membership history.
-- Other customer attributes do not trigger new historical records.

{% snapshot customers_snapshot %}

{{
    config(
        unique_key='customer_id',
        strategy='check',
        check_cols=['loyalty_tier'],
        dbt_valid_to_current="TO_TIMESTAMP_NTZ('9999-12-31')"
    )
}}

SELECT *
FROM {{ ref('stg_customers') }}

{% endsnapshot %}
