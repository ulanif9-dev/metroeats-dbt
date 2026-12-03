-- Read restaurant data from stg_restaurants.
-- Track only commission_rate changes to preserve commission history.
-- Other restaurant attributes do not trigger new historical records.

{% snapshot restaurants_snapshot %}

{{
    config(
        unique_key='restaurant_id',
        strategy='check',
        check_cols=['commission_rate'],
        dbt_valid_to_current="TO_TIMESTAMP_NTZ('9999-12-31')"
    )
}}

SELECT *
FROM {{ ref('stg_restaurants') }}

{% endsnapshot %}
