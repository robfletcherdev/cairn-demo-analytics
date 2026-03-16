-- Top products by views and purchases from GA4 ecommerce events
-- Dataset: spider2-public-data.ga4_obfuscated_sample_ecommerce

WITH item_views AS (
  SELECT
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_name') AS product_name,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_category') AS category,
    COUNT(*) AS views
  FROM `spider2-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'view_item'
    AND _TABLE_SUFFIX BETWEEN '20210101' AND '20211231'
  GROUP BY 1, 2
),
item_purchases AS (
  SELECT
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_name') AS product_name,
    SUM((SELECT value.int_value   FROM UNNEST(event_params) WHERE key = 'quantity'))     AS units_sold,
    SUM((SELECT value.double_value FROM UNNEST(event_params) WHERE key = 'price')
        * IFNULL((SELECT value.int_value FROM UNNEST(event_params) WHERE key = 'quantity'), 1)) AS revenue
  FROM `spider2-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'purchase'
    AND _TABLE_SUFFIX BETWEEN '20210101' AND '20211231'
  GROUP BY 1
)
SELECT
  v.product_name,
  v.category,
  v.views,
  COALESCE(p.units_sold, 0)                                  AS units_sold,
  ROUND(COALESCE(p.revenue, 0), 2)                           AS revenue,
  ROUND(COALESCE(p.units_sold, 0) / NULLIF(v.views, 0), 4)  AS view_to_purchase_rate
FROM item_views v
LEFT JOIN item_purchases p USING (product_name)
WHERE v.product_name IS NOT NULL
ORDER BY revenue DESC
LIMIT 25
