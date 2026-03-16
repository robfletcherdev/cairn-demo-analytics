-- Staging: GA4 events
-- Thin wrapper over events_* with key event_params extracted.
-- Source: spider2-public-data.ga4_obfuscated_sample_ecommerce

WITH source AS (
  SELECT
    user_pseudo_id,
    user_id,
    PARSE_DATE('%Y%m%d', event_date)                                            AS event_date,
    TIMESTAMP_MICROS(event_timestamp)                                           AS event_ts,
    event_name,
    -- Session
    (SELECT value.int_value   FROM UNNEST(event_params) WHERE key = 'ga_session_id')      AS session_id,
    (SELECT value.int_value   FROM UNNEST(event_params) WHERE key = 'session_number')     AS session_number,
    (SELECT value.int_value   FROM UNNEST(event_params) WHERE key = 'engaged_session_event') AS engaged,
    -- Page
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'page_title')        AS page_title,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'page_location')     AS page_location,
    -- Ecommerce
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_name')         AS item_name,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_category')     AS item_category,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'item_brand')        AS item_brand,
    (SELECT value.double_value FROM UNNEST(event_params) WHERE key = 'price')             AS item_price,
    (SELECT value.int_value   FROM UNNEST(event_params) WHERE key = 'quantity')           AS quantity,
    (SELECT value.double_value FROM UNNEST(event_params) WHERE key = 'value')             AS event_value,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'currency')          AS currency,
    -- Device & Geo
    device.category                                                             AS device_category,
    device.operating_system                                                     AS os,
    device.web_info.browser                                                     AS browser,
    device.language                                                             AS language,
    geo.country                                                                 AS country,
    geo.region                                                                  AS region,
    geo.city                                                                    AS city,
    -- Traffic
    traffic_source.source                                                       AS traffic_source,
    traffic_source.medium                                                       AS traffic_medium,
    traffic_source.name                                                         AS campaign
  FROM `spider2-public-data.ga4_obfuscated_sample_ecommerce.events_*`
)

SELECT * FROM source
