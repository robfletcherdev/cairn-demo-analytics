-- Staging: GA4 product interactions
-- One row per product per event (view_item, add_to_cart, purchase).
-- Source: spider2-public-data.ga4_obfuscated_sample_ecommerce

SELECT
  user_pseudo_id,
  PARSE_DATE('%Y%m%d', event_date)                                              AS event_date,
  TIMESTAMP_MICROS(event_timestamp)                                             AS event_ts,
  event_name,
  (SELECT value.int_value    FROM UNNEST(event_params) WHERE key = 'ga_session_id') AS session_id,
  (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_id')       AS item_id,
  (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_name')     AS item_name,
  (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_brand')    AS item_brand,
  (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_category') AS item_category,
  (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_variant')  AS item_variant,
  (SELECT value.double_value FROM UNNEST(event_params) WHERE key = 'price')         AS price,
  COALESCE(
    (SELECT value.int_value  FROM UNNEST(event_params) WHERE key = 'quantity'), 1
  )                                                                             AS quantity
FROM `spider2-public-data.ga4_obfuscated_sample_ecommerce.events_*`
WHERE event_name IN ('view_item', 'add_to_cart', 'remove_from_cart', 'purchase')
