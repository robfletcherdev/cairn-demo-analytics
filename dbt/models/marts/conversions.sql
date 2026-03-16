-- Mart: Conversion funnel metrics from GA4
-- Users at each funnel stage, with conversion rates between stages.

WITH funnel_stages AS (
  SELECT
    event_date                                         AS date,
    user_pseudo_id,
    MAX(CASE WHEN event_name = 'session_start'  THEN 1 ELSE 0 END) AS had_session,
    MAX(CASE WHEN event_name = 'view_item'      THEN 1 ELSE 0 END) AS viewed_item,
    MAX(CASE WHEN event_name = 'add_to_cart'    THEN 1 ELSE 0 END) AS added_to_cart,
    MAX(CASE WHEN event_name = 'begin_checkout' THEN 1 ELSE 0 END) AS began_checkout,
    MAX(CASE WHEN event_name = 'purchase'       THEN 1 ELSE 0 END) AS purchased
  FROM {{ ref('stg_events') }}
  GROUP BY 1, 2
),

daily_funnel AS (
  SELECT
    date,
    SUM(had_session)    AS sessions,
    SUM(viewed_item)    AS item_viewers,
    SUM(added_to_cart)  AS cart_adders,
    SUM(began_checkout) AS checkout_starters,
    SUM(purchased)      AS purchasers
  FROM funnel_stages
  GROUP BY 1
)

SELECT
  date,
  sessions,
  item_viewers,
  cart_adders,
  checkout_starters,
  purchasers,
  ROUND(item_viewers     / NULLIF(sessions, 0)          * 100, 2) AS view_rate_pct,
  ROUND(cart_adders      / NULLIF(item_viewers, 0)      * 100, 2) AS cart_rate_pct,
  ROUND(checkout_starters / NULLIF(cart_adders, 0)      * 100, 2) AS checkout_rate_pct,
  ROUND(purchasers       / NULLIF(checkout_starters, 0) * 100, 2) AS purchase_rate_pct,
  ROUND(purchasers       / NULLIF(sessions, 0)          * 100, 2) AS overall_conversion_pct
FROM daily_funnel
ORDER BY date
