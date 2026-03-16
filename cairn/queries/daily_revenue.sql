-- Daily revenue trend from GA4 ecommerce purchase events
-- Dataset: spider2-public-data.ga4_obfuscated_sample_ecommerce

SELECT
  PARSE_DATE('%Y%m%d', event_date) AS date,
  COUNT(DISTINCT user_pseudo_id)   AS buyers,
  COUNT(*)                         AS transactions,
  ROUND(
    SUM(
      (SELECT value.double_value FROM UNNEST(event_params) WHERE key = 'value')
    ), 2
  )                                AS revenue,
  ROUND(
    SUM(
      (SELECT value.double_value FROM UNNEST(event_params) WHERE key = 'value')
    ) / NULLIF(COUNT(*), 0), 2
  )                                AS avg_order_value
FROM `spider2-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE event_name = 'purchase'
  AND _TABLE_SUFFIX BETWEEN '20210101' AND '20211231'
GROUP BY 1
ORDER BY 1
