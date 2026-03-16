-- Mart: Revenue by channel and date
-- Combines GA360 session revenue with GA4 purchase events.
-- Joinable on date; sources kept separate due to different visitor ID schemes.

WITH ga360_daily AS (
  SELECT
    session_date             AS date,
    'GA360'                  AS source_system,
    channel,
    traffic_source,
    traffic_medium,
    SUM(transactions)        AS transactions,
    SUM(revenue_usd)         AS revenue_usd,
    COUNT(DISTINCT visitor_id) AS unique_visitors,
    COUNT(*)                 AS sessions
  FROM {{ ref('stg_sessions') }}
  WHERE transactions > 0
  GROUP BY 1, 2, 3, 4, 5
),

ga4_daily AS (
  SELECT
    event_date               AS date,
    'GA4'                    AS source_system,
    traffic_medium           AS channel,
    traffic_source,
    traffic_medium,
    COUNT(*)                 AS transactions,
    SUM(COALESCE(event_value, 0)) AS revenue_usd,
    COUNT(DISTINCT user_pseudo_id) AS unique_visitors,
    COUNT(DISTINCT session_id)     AS sessions
  FROM {{ ref('stg_events') }}
  WHERE event_name = 'purchase'
  GROUP BY 1, 2, 3, 4, 5
)

SELECT * FROM ga360_daily
UNION ALL
SELECT * FROM ga4_daily
ORDER BY date, source_system, channel
