-- Staging: GA360 sessions
-- Thin wrapper over ga_sessions_* with renamed, cast, and flattened columns.
-- Source: spider2-public-data.google_analytics_sample

WITH source AS (
  SELECT
    fullVisitorId                                       AS visitor_id,
    visitId                                             AS visit_id,
    visitNumber                                         AS visit_number,
    PARSE_DATE('%Y%m%d', date)                          AS session_date,
    TIMESTAMP_SECONDS(visitStartTime)                   AS session_start_ts,
    channelGrouping                                     AS channel,
    trafficSource.source                                AS traffic_source,
    trafficSource.medium                                AS traffic_medium,
    trafficSource.campaign                              AS campaign,
    device.browser                                      AS browser,
    device.operatingSystem                              AS os,
    device.deviceCategory                               AS device_category,
    device.isMobile                                     AS is_mobile,
    geoNetwork.country                                  AS country,
    geoNetwork.region                                   AS region,
    geoNetwork.city                                     AS city,
    COALESCE(totals.visits, 0)                          AS visits,
    COALESCE(totals.hits, 0)                            AS hits,
    COALESCE(totals.pageviews, 0)                       AS pageviews,
    COALESCE(totals.timeOnSite, 0)                      AS time_on_site_s,
    COALESCE(totals.bounces, 0)                         AS bounces,
    COALESCE(totals.newVisits, 0)                       AS new_visits,
    COALESCE(totals.transactions, 0)                    AS transactions,
    COALESCE(totals.transactionRevenue, 0) / 1000000    AS revenue_usd
  FROM `spider2-public-data.google_analytics_sample.ga_sessions_*`
)

SELECT * FROM source
