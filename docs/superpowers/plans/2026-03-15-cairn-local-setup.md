# Cairn Local Setup Implementation Plan

> **For agentic workers:** REQUIRED: Use superpowers:subagent-driven-development (if subagents available) or superpowers:executing-plans to implement this plan. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a BigQuery connector with ADC support in Cairn, wire it into Docker Compose, and complete the manual steps to connect the cairn-demo-analytics repo end-to-end.

**Architecture:** A `BigQueryConnector` class implementing the existing `WarehouseConnector` interface, using the `@google-cloud/bigquery` SDK with Application Default Credentials (no JSON key required). ADC credentials from the host are volume-mounted into the `api` Docker container. Manual setup steps (GitHub OAuth, repo connection, data sources) follow the code work.

**Tech Stack:** `@google-cloud/bigquery` Node.js SDK, Vitest, Docker Compose, Cairn monorepo (pnpm + Turborepo)

---

## Chunk 1: BigQuery Connector

### Task 1: Install `@google-cloud/bigquery`

**Files:**
- Modify: `packages/api/package.json`

- [ ] **Step 1: Add the dependency**

```bash
cd ~/Documents/Github/cairn
pnpm --filter @cairn/api add @google-cloud/bigquery
```

- [ ] **Step 2: Verify install**

```bash
pnpm --filter @cairn/api ls @google-cloud/bigquery
```

Expected: version printed, no errors.

- [ ] **Step 3: Commit**

```bash
git add packages/api/package.json pnpm-lock.yaml
git commit -m "feat: add @google-cloud/bigquery dependency"
```

---

### Task 2: BigQuery connector — unit tests + implementation

**Files:**
- Create: `packages/api/src/warehouse/connectors/bigquery.ts`
- Create: `packages/api/src/warehouse/connectors/bigquery.test.ts`
- Modify: `packages/api/src/warehouse/connector.ts` (register the `bigquery` case)

#### Step 2a — Write failing unit tests

- [ ] **Step 1: Create the test file**

`packages/api/src/warehouse/connectors/bigquery.test.ts`:

```typescript
import { describe, it, expect, vi, beforeEach } from "vitest";
import { BigQueryConnector } from "./bigquery.js";
import type { WarehouseConfig } from "@cairn/core";

// ---------------------------------------------------------------------------
// Unit tests — mock the BigQuery SDK, no GCP required
// ---------------------------------------------------------------------------

vi.mock("@google-cloud/bigquery", () => {
  // query() returns SimpleQueryRowsResponse = [rows, IJob] — a 2-tuple, not 3
  const mockQuery = vi.fn().mockResolvedValue([[{ value: 1 }], {}]);
  const mockGetTables = vi.fn().mockResolvedValue([[
    {
      metadata: {
        kind: "bigquery#table",
        tableReference: { datasetId: "my_dataset", tableId: "sessions" },
        type: "TABLE",
        schema: {
          fields: [
            { name: "user_id", type: "STRING", mode: "NULLABLE" },
            { name: "created_at", type: "TIMESTAMP", mode: "NULLABLE" },
          ],
        },
      },
    },
  ]]);

  const mockDataset = vi.fn().mockReturnValue({ getTables: mockGetTables });

  const BigQuery = vi.fn().mockImplementation(() => ({
    query: mockQuery,
    dataset: mockDataset,
  }));

  return { BigQuery };
});

describe("BigQueryConnector", () => {
  let connector: BigQueryConnector;
  const config: WarehouseConfig = { project: "my-project", dataset: "my_dataset" };

  beforeEach(() => {
    connector = new BigQueryConnector();
    vi.clearAllMocks();
  });

  it("has type 'bigquery'", () => {
    expect(connector.type).toBe("bigquery");
  });

  it("connect() succeeds with ADC (empty credentials)", async () => {
    await expect(connector.connect({}, config)).resolves.not.toThrow();
  });

  it("testConnection() returns success after connect", async () => {
    await connector.connect({}, config);
    const result = await connector.testConnection();
    expect(result.success).toBe(true);
    expect(typeof result.latencyMs).toBe("number");
  });

  it("testConnection() fails if connect() was never called", async () => {
    const result = await connector.testConnection();
    expect(result.success).toBe(false);
    expect(result.message).toMatch(/not connected/i);
  });

  it("executeQuery() returns columnar results", async () => {
    await connector.connect({}, config);
    const result = await connector.executeQuery("SELECT 1 AS value");
    expect(result.columns).toHaveLength(1);
    expect(result.columns[0]?.name).toBe("value");
    expect(result.rows).toHaveLength(1);
    expect(result.truncated).toBe(false);
    expect(typeof result.executionMs).toBe("number");
  });

  it("executeQuery() throws if not connected", async () => {
    await expect(
      connector.executeQuery("SELECT 1")
    ).rejects.toThrow(/not connected/i);
  });

  it("introspectSchema() returns table list for configured dataset", async () => {
    await connector.connect({}, config);
    const schema = await connector.introspectSchema();
    expect(schema.tables).toHaveLength(1);
    expect(schema.tables[0]?.name).toBe("sessions");
    expect(schema.tables[0]?.columns).toHaveLength(2);
  });

  it("disconnect() clears the client without error", async () => {
    await connector.connect({}, config);
    await expect(connector.disconnect()).resolves.not.toThrow();
  });
});
```

- [ ] **Step 2: Run the tests to verify they fail**

```bash
cd ~/Documents/Github/cairn
pnpm --filter @cairn/api test src/warehouse/connectors/bigquery.test.ts
```

Expected: FAIL — `Cannot find module './bigquery.js'`

#### Step 2b — Implement the connector

- [ ] **Step 3: Create the BigQuery connector**

`packages/api/src/warehouse/connectors/bigquery.ts`:

```typescript
import { BigQuery, type BigQueryOptions } from "@google-cloud/bigquery";
import type {
  WarehouseConfig,
  WarehouseTestResult,
  WarehouseQueryResult,
  WarehouseSchemaInfo,
  WarehouseTableInfo,
  WarehouseColumnInfo,
  WarehouseColumn,
} from "@cairn/core";
import type { WarehouseConnector } from "../connector.js";

const MAX_ROWS = 10_000;

function normaliseBqType(bqType: string): string {
  const t = bqType.toUpperCase();
  if (t === "INTEGER" || t === "INT64") return "integer";
  if (t === "FLOAT" || t === "FLOAT64" || t === "NUMERIC" || t === "BIGNUMERIC") return "float";
  if (t === "BOOLEAN" || t === "BOOL") return "boolean";
  if (t === "TIMESTAMP" || t === "DATE" || t === "TIME" || t === "DATETIME") return "datetime";
  if (t === "JSON") return "json";
  if (t === "RECORD" || t === "STRUCT") return "json";
  return "string";
}

export class BigQueryConnector implements WarehouseConnector {
  readonly type = "bigquery" as const;

  private client: BigQuery | null = null;
  private dataset: string | null = null;

  async connect(
    credentials: Record<string, unknown>,
    config: WarehouseConfig
  ): Promise<void> {
    const options: BigQueryOptions = {};

    if (config.project) {
      options.projectId = config.project;
    }

    // If a service account key JSON is provided in credentials, use it.
    // Otherwise, fall through to Application Default Credentials (ADC).
    if (credentials.keyFilename) {
      options.keyFilename = credentials.keyFilename as string;
    } else if (credentials.credentials) {
      options.credentials = credentials.credentials as Record<string, unknown>;
    }

    this.client = new BigQuery(options);
    this.dataset = (config.dataset as string | undefined) ?? null;
  }

  async disconnect(): Promise<void> {
    this.client = null;
    this.dataset = null;
  }

  async testConnection(): Promise<WarehouseTestResult> {
    if (!this.client) {
      return { success: false, message: "Not connected. Call connect() first.", latencyMs: 0 };
    }
    const start = Date.now();
    try {
      await this.client.query({ query: "SELECT 1 AS _ping", useLegacySql: false });
      return { success: true, message: "Connection successful", latencyMs: Date.now() - start };
    } catch (err) {
      return {
        success: false,
        message: err instanceof Error ? err.message : String(err),
        latencyMs: Date.now() - start,
      };
    }
  }

  async executeQuery(sql: string, _params?: unknown[]): Promise<WarehouseQueryResult> {
    if (!this.client) {
      throw new Error("BigQueryConnector: not connected. Call connect() first.");
    }
    const start = Date.now();

    // query() with a Query object returns SimpleQueryRowsResponse = [rows, IJob].
    // Schema fields are NOT included in this response — derive column names from row keys.
    const [rows] = await this.client.query({
      query: sql,
      useLegacySql: false,
    });

    const typedRows = rows as Record<string, unknown>[];
    const columnNames = typedRows.length > 0 ? Object.keys(typedRows[0]!) : [];

    const columns: WarehouseColumn[] = columnNames.map((name) => ({
      name,
      type: "string", // type info not available via SimpleQueryRowsResponse
      nativeType: "STRING",
    }));

    // Convert object rows to arrays in column order
    const allRows = typedRows.map((row) => columnNames.map((name) => row[name] ?? null));

    const truncated = allRows.length > MAX_ROWS;
    return {
      columns,
      rows: truncated ? allRows.slice(0, MAX_ROWS) : allRows,
      rowCount: allRows.length,
      truncated,
      executionMs: Date.now() - start,
    };
  }

  async introspectSchema(datasetId?: string): Promise<WarehouseSchemaInfo> {
    if (!this.client) {
      throw new Error("BigQueryConnector: not connected. Call connect() first.");
    }

    const targetDataset = datasetId ?? this.dataset;
    if (!targetDataset) {
      throw new Error("BigQueryConnector: no dataset specified. Pass a datasetId or set config.dataset.");
    }

    const [tables] = await this.client.dataset(targetDataset).getTables();

    const tableInfos: WarehouseTableInfo[] = tables.map((table) => {
      const meta = table.metadata as {
        type?: string;
        tableReference: { datasetId: string; tableId: string };
        schema?: { fields?: Array<{ name: string; type: string; mode?: string; description?: string }> };
      };

      const columns: WarehouseColumnInfo[] = (meta.schema?.fields ?? []).map((f) => ({
        name: f.name,
        type: normaliseBqType(f.type),
        nullable: f.mode !== "REQUIRED",
        description: f.description,
      }));

      return {
        schema: meta.tableReference.datasetId,
        name: meta.tableReference.tableId,
        type: meta.type === "VIEW" ? "view" : "table",
        columns,
      };
    });

    return { tables: tableInfos };
  }
}
```

- [ ] **Step 4: Run the unit tests**

```bash
pnpm --filter @cairn/api test src/warehouse/connectors/bigquery.test.ts
```

Expected: all tests PASS.

#### Step 2c — Register in the factory

- [ ] **Step 5: Add the `bigquery` case to `connector.ts`**

In `packages/api/src/warehouse/connector.ts`, add the bigquery case inside the switch:

```typescript
case "bigquery": {
  const { BigQueryConnector } = await import(
    "./connectors/bigquery.js"
  );
  return new BigQueryConnector();
}
```

- [ ] **Step 6: Update the factory unit tests in `connector.test.ts`**

Add this test inside `describe("createConnector factory", ...)`. No `vi.mock` is needed here — `createConnector("bigquery")` instantiates a `BigQueryConnector` but `new BigQuery()` is only called in `connect()`, which this test doesn't call. The `.type` check is safe without a mock.

```typescript
it("returns a connector with type=bigquery for 'bigquery'", async () => {
  const connector = await createConnector("bigquery");
  expect(connector.type).toBe("bigquery");
});
```

- [ ] **Step 7: Run all warehouse tests**

```bash
pnpm --filter @cairn/api test src/warehouse/
```

Expected: all tests PASS.

- [ ] **Step 8: Commit**

```bash
git add packages/api/src/warehouse/connectors/bigquery.ts \
        packages/api/src/warehouse/connectors/bigquery.test.ts \
        packages/api/src/warehouse/connector.ts \
        packages/api/src/warehouse/connector.test.ts
git commit -m "feat: add BigQuery connector with ADC support"
```

---

### Task 3: BigQuery connector — integration tests

**Files:**
- Modify: `packages/api/src/warehouse/connectors/bigquery.test.ts`

These tests are skipped unless ADC is configured locally (`GOOGLE_APPLICATION_CREDENTIALS` or `gcloud auth application-default login`).

- [ ] **Step 1: Append integration tests to the test file**

Add at the bottom of `packages/api/src/warehouse/connectors/bigquery.test.ts`:

```typescript
// ---------------------------------------------------------------------------
// Integration tests — require ADC credentials on disk
// ---------------------------------------------------------------------------

import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const adcPath =
  process.env.GOOGLE_APPLICATION_CREDENTIALS ??
  join(homedir(), ".config", "gcloud", "application_default_credentials.json");

const hasADC = existsSync(adcPath);

describe.skipIf(!hasADC)("BigQueryConnector integration (live BigQuery)", () => {
  const config: WarehouseConfig = {
    project: process.env.GOOGLE_CLOUD_PROJECT ?? "spider2-public-data",
    dataset: "google_analytics_sample",
  };

  it("testConnection() succeeds against BigQuery", async () => {
    const connector = new BigQueryConnector();
    await connector.connect({}, config);
    const result = await connector.testConnection();
    await connector.disconnect();
    expect(result.success).toBe(true);
  });

  it("executeQuery() runs a simple SELECT against ga_sessions_", async () => {
    const connector = new BigQueryConnector();
    await connector.connect({}, config);
    const result = await connector.executeQuery(
      "SELECT fullVisitorId FROM `spider2-public-data.google_analytics_sample.ga_sessions_20170801` LIMIT 5"
    );
    await connector.disconnect();
    expect(result.columns.length).toBeGreaterThan(0);
    expect(result.rows.length).toBe(5);
  });

  it("introspectSchema() lists tables in google_analytics_sample", async () => {
    const connector = new BigQueryConnector();
    await connector.connect({}, config);
    const schema = await connector.introspectSchema("google_analytics_sample");
    await connector.disconnect();
    expect(schema.tables.length).toBeGreaterThan(0);
  });
});
```

- [ ] **Step 2: Run with ADC to verify integration tests pass (skip if no ADC yet)**

```bash
GOOGLE_CLOUD_PROJECT=<your-billing-project> \
  pnpm --filter @cairn/api test src/warehouse/connectors/bigquery.test.ts
```

Expected: unit tests PASS, integration tests PASS (or SKIP if no ADC).

- [ ] **Step 3: Commit**

```bash
git add packages/api/src/warehouse/connectors/bigquery.test.ts
git commit -m "test: add BigQuery connector integration tests"
```

---

## Chunk 2: Docker + Manual Setup

### Task 4: Mount ADC credentials into the Docker container

**Files:**
- Modify: `docker/docker-compose.yml` (add volume mount to `api` service)

- [ ] **Step 1: Add the gcloud volume mount to the `api` service**

In `docker/docker-compose.yml`, add to the `api` service's `volumes` list:

```yaml
- ~/.config/gcloud:/root/.config/gcloud:ro
```

The full `api.volumes` block should look like:

```yaml
volumes:
  - ../packages:/app/packages
  - /app/node_modules
  - /app/packages/core/node_modules
  - /app/packages/api/node_modules
  - /app/packages/web/node_modules
  - ~/.config/gcloud:/root/.config/gcloud:ro
```

- [ ] **Step 2: Commit**

```bash
git add docker/docker-compose.yml
git commit -m "chore: mount host ADC credentials into api container"
```

---

### Task 5: Manual setup checklist

These steps are performed manually in a browser and terminal, not automated.

#### Prerequisites

- [ ] Run `gcloud auth application-default login` on the host
- [ ] Verify credentials exist: `ls ~/.config/gcloud/application_default_credentials.json`

#### GitHub OAuth App

- [ ] Go to GitHub → Settings → Developer Settings → OAuth Apps → New OAuth App
- [ ] Set **Homepage URL** to `http://localhost:5173`
- [ ] Set **Authorization callback URL** to `http://localhost:5173/auth/callback/github`
- [ ] Copy the **Client ID**
- [ ] Click **Generate a new client secret** and copy the secret
- [ ] Add to `docker/docker-compose.yml` under the `api` service environment:
  ```yaml
  GITHUB_CLIENT_ID: <your-client-id>
  GITHUB_CLIENT_SECRET: <your-client-secret>
  ```

#### Run Cairn

- [ ] `docker compose -f docker/docker-compose.yml up` (from `~/Documents/Github/cairn`)
- [ ] Wait for all three services (postgres, api, web) to be healthy
- [ ] Run migrations inside the container:
  ```bash
  docker compose -f docker/docker-compose.yml exec api pnpm db:migrate
  docker compose -f docker/docker-compose.yml exec api pnpm db:seed
  ```
- [ ] Open `http://localhost:5173` and sign in with GitHub

#### Connect the demo repo

- [ ] Navigate to **Settings → Repository**
- [ ] Enter the repo URL: `https://github.com/<owner>/cairn-demo-analytics`
- [ ] Wait for the initial sync to complete

#### Add BigQuery data sources

- [ ] Navigate to **Settings → Data Sources**
- [ ] Add the first connection:
  - **ID:** `ga360`
  - **Type:** BigQuery
  - **Project:** `spider2-public-data`
  - **Dataset:** `google_analytics_sample`
- [ ] Add the second connection:
  - **ID:** `ga4`
  - **Type:** BigQuery
  - **Project:** `spider2-public-data`
  - **Dataset:** `ga4_obfuscated_sample_ecommerce`
- [ ] Test both connections — both should show as healthy
- [ ] **Note the UUID assigned to each connection** (visible in the data source detail view)

#### Fix warehouse ID placeholders

- [ ] Replace placeholders in all three dashboard files:
  - `cairn/dashboards/ecommerce-overview.dashboard.json`
  - `cairn/dashboards/ga4-user-engagement.dashboard.json`
  - `cairn/dashboards/ga360-revenue.dashboard.json`
  - Replace `__WAREHOUSE_GA360__` → UUID of the `ga360` connection
  - Replace `__WAREHOUSE_GA4__` → UUID of the `ga4` connection

  Quick approach using sed (run from the demo repo root):
  ```bash
  GA360_UUID=<paste-uuid-here>
  GA4_UUID=<paste-uuid-here>
  find cairn/dashboards -name "*.json" \
    -exec sed -i '' "s/__WAREHOUSE_GA360__/$GA360_UUID/g" {} \; \
    -exec sed -i '' "s/__WAREHOUSE_GA4__/$GA4_UUID/g" {} \;
  ```

- [ ] Verify the replacements:
  ```bash
  grep -r "__WAREHOUSE_" cairn/dashboards/
  ```
  Expected: no output (all placeholders replaced).

- [ ] Commit and push:
  ```bash
  git add cairn/dashboards/
  git commit -m "chore: replace warehouse ID placeholders with real UUIDs"
  git push
  ```

- [ ] Trigger a repo re-sync in Cairn (or wait for automatic sync)
- [ ] Open the dashboards in Cairn and verify they load without errors

---

## Success Criteria

- [ ] All warehouse unit tests pass: `pnpm --filter @cairn/api test src/warehouse/`
- [ ] Cairn is running at `http://localhost:5173`
- [ ] Both BigQuery data sources show as **connected** in Cairn
- [ ] All three dashboards load and display data
- [ ] Saved queries in `cairn/queries/` execute successfully
