# cairn-demo-analytics

Reference analytics repo for [Cairn](https://github.com/robfletcherdev/cairn) — a generative BI platform.

This repo demonstrates what a connected analytics repo looks like: dashboards, saved queries, and dbt models all living in git, with Cairn serving as the tool that reads, indexes, and edits them.

## Datasets

All data comes from BigQuery public datasets via `spider2-public-data`:

| ID | Dataset | Description |
|---|---|---|
| `ga360` | `google_analytics_sample` | Google Analytics 360 sessions — traffic, revenue, e-commerce |
| `ga4` | `ga4_obfuscated_sample_ecommerce` | GA4 obfuscated e-commerce — events, products, user journeys |

No credentials are required to query these datasets from BigQuery (they are public).

## Dashboards

| File | Description |
|---|---|
| `cairn/dashboards/ga360-revenue.dashboard.json` | Traffic source revenue, monthly trends, channel performance table |
| `cairn/dashboards/ga4-user-engagement.dashboard.json` | Daily active users, device breakdown, top events, retention cohorts |
| `cairn/dashboards/ecommerce-overview.dashboard.json` | Combined KPIs, top products, purchase funnel, daily revenue trend |

## Saved Queries

| File | Description |
|---|---|
| `cairn/queries/daily_revenue.sql` | Daily revenue, buyers, and AOV from GA4 purchase events |
| `cairn/queries/top_products.sql` | Top 25 products by revenue with view-to-purchase rate |
| `cairn/queries/user_cohorts.sql` | Weekly retention cohorts by first-visit month |

## dbt Models

```
dbt/
├── models/
│   ├── staging/
│   │   ├── stg_sessions.sql     — GA360 sessions, flattened and cast
│   │   ├── stg_events.sql       — GA4 events with key params extracted
│   │   └── stg_products.sql     — GA4 product interactions (view/cart/purchase)
│   └── marts/
│       ├── revenue.sql          — Revenue by channel and date (GA360 + GA4)
│       ├── engagement.sql       — Daily engagement metrics by device and country
│       └── conversions.sql      — Purchase funnel with conversion rates
└── dbt_project.yml
```

Cairn reads dbt metadata (models, descriptions, lineage) to populate its semantic layer. It does not execute dbt.

## Connecting to Cairn

1. Install the [Cairn GitHub App](https://github.com/apps/cairn) on this repo
2. In Cairn: **Settings → Repository** → enter this repo URL
3. Cairn runs an initial sync and indexes all dashboards and queries
4. Go to **Settings → Data Sources** and add your BigQuery credentials for `ga360` and `ga4`

### Warehouse IDs in dashboard JSON

The `warehouse_id` fields in dashboard JSON files contain placeholder strings (`__WAREHOUSE_GA360__`, `__WAREHOUSE_GA4__`) that must be replaced with the UUIDs Cairn assigns after you connect your data sources. After connecting:

1. Find the warehouse UUIDs in **Settings → Data Sources**
2. Replace all occurrences of `__WAREHOUSE_GA360__` and `__WAREHOUSE_GA4__` in the dashboard files, or let Cairn's AI assistant do it for you

## Repository Structure

```
cairn-demo-analytics/
├── cairn/
│   ├── cairn.config.yaml        — Org config and data source metadata
│   ├── dashboards/              — Dashboard JSON files (*.dashboard.json)
│   ├── queries/                 — Saved SQL queries (*.sql)
│   ├── semantic-layer/          — (future) Semantic layer definitions
│   ├── schedules/               — (future) Scheduled query configs
│   └── skills/                  — (future) Custom AI skills
├── dbt/                         — dbt project
└── README.md
```
