# Cairn Local Setup — Design Spec

**Date:** 2026-03-15
**Goal:** Get Cairn running locally against the cairn-demo-analytics repo, simulating the full adopter onboarding experience.

---

## Context

This repo (`cairn-demo-analytics`) is a reference analytics repo for Cairn — a generative BI platform being built by the repo owner. The goal is to exercise the adopter experience end-to-end: connect a real analytics repo, add BigQuery data sources, and use the dashboards and saved queries.

Cairn runs locally via Docker Compose (`docker/docker-compose.yml`) with volume-mounted source code for hot-reload iteration. The owner is already running Cairn in Docker for development, so this setup builds on an existing workflow.

---

## Setup Stages

### Stage 1 — GCP Application Default Credentials

The demo repo queries two BigQuery public datasets hosted under `spider2-public-data`. Cairn uses Application Default Credentials (ADC) — Google's recommended approach for local dev — rather than service account key files.

**Steps:**
1. Install the [Google Cloud CLI](https://cloud.google.com/sdk/docs/install) if not already installed
2. Run: `gcloud auth application-default login`
3. Ensure you have a GCP project with the BigQuery API enabled (for billing)

ADC stores credentials at `~/.config/gcloud/application_default_credentials.json`. Since Cairn runs in Docker, this directory must be mounted into the `api` container — see Stage 3.

No special access request is needed for `spider2-public-data` — any authenticated GCP user can query it.

### Stage 2 — GitHub OAuth App

Cairn uses Auth.js for authentication and requires at least one OAuth provider. A GitHub OAuth App is the simplest option.

**Steps:**
1. Go to GitHub → Settings → Developer Settings → OAuth Apps → New OAuth App
2. Set Homepage URL to `http://localhost:5173`
3. Set Authorization callback URL to `http://localhost:5173/auth/callback/github`
4. Copy the Client ID and generate a Client Secret
5. Add to Cairn's docker-compose environment:
   ```
   GITHUB_CLIENT_ID=<id>
   GITHUB_CLIENT_SECRET=<secret>
   ```

### Stage 3 — Run Cairn

With credentials in place, start Cairn and initialise the database.

```bash
cd ~/Documents/Github/cairn
docker compose -f docker/docker-compose.yml up
```

The `api` container needs access to the host's ADC credentials. Add a volume mount to the `api` service in `docker-compose.yml`:

```yaml
volumes:
  - ~/.config/gcloud:/root/.config/gcloud:ro
```

Once containers are healthy, run migrations and seed **inside the `api` container** (which has the correct `DATABASE_URL` wired to the internal Postgres service):

```bash
docker compose -f docker/docker-compose.yml exec api pnpm db:migrate
docker compose -f docker/docker-compose.yml exec api pnpm db:seed
```

> `AUTH_SECRET` is already set to a dev value in docker-compose — no action needed locally.

Cairn will be available at `http://localhost:5173`.

### Stage 4 — Connect the Demo Repo

In Cairn's UI:
- Navigate to **Settings → Repository**
- Enter the demo repo URL: `https://github.com/<owner>/cairn-demo-analytics`
- Cairn runs an initial sync and indexes dashboards, saved queries, and dbt models

Cairn reads `cairn/cairn.config.yaml` during sync — this file is already committed to the repo and declares the org name, dbt project root, and the two data source IDs (`ga360`, `ga4`).

### Stage 5 — Add BigQuery Data Sources

In Cairn's UI:
- Navigate to **Settings → Data Sources**
- Add two BigQuery connections:

| ID    | Project              | Dataset                          |
|-------|----------------------|----------------------------------|
| ga360 | spider2-public-data  | google_analytics_sample          |
| ga4   | spider2-public-data  | ga4_obfuscated_sample_ecommerce  |

- No credentials to upload — Cairn uses ADC from the mounted gcloud directory
- **The IDs must exactly match the `id` values in `cairn/cairn.config.yaml`** (`ga360` and `ga4`) — mismatched IDs will break warehouse resolution
- Note the UUID Cairn assigns to each connection (visible in the data source detail view in the UI)

### Stage 6 — Fix Warehouse ID Placeholders

The dashboard JSON files contain placeholder strings that must be replaced with the real warehouse UUIDs:

- `__WAREHOUSE_GA360__` → UUID assigned to the ga360 connection
- `__WAREHOUSE_GA4__` → UUID assigned to the ga4 connection

This can be done manually or by asking Cairn's AI assistant to do it. Files affected:
- `cairn/dashboards/ecommerce-overview.dashboard.json`
- `cairn/dashboards/ga4-user-engagement.dashboard.json`
- `cairn/dashboards/ga360-revenue.dashboard.json`

Commit and push the updated files so Cairn picks them up on next sync.

> Saved queries in `cairn/queries/` are plain SQL with no `warehouse_id` fields — they do not need editing.

---

## Success Criteria

- Cairn is running and accessible at `http://localhost:5173`
- The demo repo is connected and all dashboards/queries are indexed
- Both BigQuery data sources are connected and show as healthy
- Dashboards load and queries execute successfully against the public BigQuery datasets

---

## Out of Scope

- GitHub App installation (repo connection uses direct URL, not GitHub App, for this local test)
- dbt execution (Cairn reads dbt metadata only, does not run dbt)
- Production deployment
