-- Mart: User engagement metrics from GA4
-- Daily engagement summary with device and geo breakdown.

SELECT
  event_date                                           AS date,
  device_category,
  country,
  COUNT(DISTINCT user_pseudo_id)                       AS dau,
  COUNT(DISTINCT session_id)                           AS sessions,
  COUNTIF(engaged = 1)                                 AS engaged_sessions,
  ROUND(
    COUNTIF(engaged = 1) / NULLIF(COUNT(DISTINCT session_id), 0) * 100, 2
  )                                                    AS engagement_rate_pct,
  COUNT(*)                                             AS total_events,
  ROUND(COUNT(*) / NULLIF(COUNT(DISTINCT session_id), 0), 1) AS events_per_session
FROM {{ ref('stg_events') }}
GROUP BY 1, 2, 3
ORDER BY date, dau DESC
