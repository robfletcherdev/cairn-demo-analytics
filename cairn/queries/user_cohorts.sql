-- Weekly user retention cohorts from GA4 session events
-- Dataset: spider2-public-data.ga4_obfuscated_sample_ecommerce

WITH user_sessions AS (
  SELECT
    user_pseudo_id,
    PARSE_DATE('%Y%m%d', event_date)                                           AS activity_date,
    MIN(PARSE_DATE('%Y%m%d', event_date)) OVER (PARTITION BY user_pseudo_id)  AS first_visit_date
  FROM `spider2-public-data.ga4_obfuscated_sample_ecommerce.events_*`
  WHERE event_name = 'session_start'
    AND _TABLE_SUFFIX BETWEEN '20210101' AND '20211231'
)
SELECT
  FORMAT_DATE('%Y-%m', first_visit_date)                              AS cohort_month,
  CAST(
    DATE_DIFF(activity_date, first_visit_date, DAY) / 7 AS INT64
  )                                                                   AS week_number,
  COUNT(DISTINCT user_pseudo_id)                                      AS active_users
FROM user_sessions
GROUP BY 1, 2
HAVING week_number BETWEEN 0 AND 12
ORDER BY cohort_month, week_number
