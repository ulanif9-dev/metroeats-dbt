-- If this fails, a customer has no current version or multiple current versions.
-- The Bronze-to-Silver simulation should leave exactly one current customer version.

SELECT
    customer_id,
    COUNT(CASE WHEN is_current = TRUE THEN 1 END)
        AS current_version_count
FROM {{ ref('dim_customer') }}
GROUP BY customer_id
HAVING COUNT(CASE WHEN is_current = TRUE THEN 1 END) <> 1
