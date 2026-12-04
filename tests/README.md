# Cross-destination sync tests

These tests prove the `cloudquery-cli` skill's advice holds against real
integrations and real destination databases. They run **real AWS, GCP and Azure
syncs**, not a test integration, because the skill is about cloud inventory and a
synthetic source would not exercise the types that matter.

They are **not** part of CI and **not** part of the pre-commit hook. They need
cloud credentials, a CloudQuery login and local containers, and they cost API
calls. Run them by hand when the skill's claims about schemas, types or
destinations change.

## What they check

For each destination, one sync of five tables, then:

- every table has rows;
- `_cq_id` and `_cq_sync_time` are populated;
- a plain column (`gcp_storage_buckets.location`) survives the round trip;
- a `json` column (`azure_resources_resource_groups.tags`) parses back to an
  object or array;
- the sync summary reports no source, destination or state errors.

The tables span the Arrow types the skill tells agents to expect: `utf8`,
`uuid`, `int64`, `bool`, `binary`, `timestamp[us, tz=UTC]` and `json`.

## Prerequisites

```bash
cloudquery login
aws sso login --profile env0-playground
gcloud auth application-default login
az login
```

Local databases for the Postgres and ClickHouse arms:

```bash
docker run -d --name cq-pg -p 15432:5432 -e POSTGRES_USER=cqtest -e POSTGRES_PASSWORD=cqtest -e POSTGRES_DB=cqtest postgres:17-alpine
```

```bash
docker run -d --name cq-ch -p 18123:8123 -p 19000:9000 -e CLICKHOUSE_USER=cqtest -e CLICKHOUSE_PASSWORD=cqtest -e CLICKHOUSE_DB=cqtest clickhouse/clickhouse-server:24-alpine
```

`sqlite3` and `duckdb` must be on `PATH`.

## Run

```bash
./run-sync-matrix.sh
```

One destination only:

```bash
CQ_TEST_DESTINATIONS=sqlite ./run-sync-matrix.sh
```

## Settings

| Variable | Default |
| --- | --- |
| `CQ_TEST_DESTINATIONS` | `sqlite duckdb postgresql clickhouse` |
| `CQ_TEST_AWS_PROFILE` | `env0-playground` |
| `CQ_TEST_AWS_REGION` | `us-east-1` |
| `CQ_TEST_GCP_PROJECT` | `env0-playground-01` |
| `CQ_TEST_AZURE_SUBSCRIPTION` | the Playground subscription |
| `CQ_TEST_PG_DSN` | `postgresql://cqtest:cqtest@localhost:15432/cqtest?sslmode=disable` |
| `CQ_TEST_CH_DSN` | `clickhouse://cqtest:cqtest@localhost:19000/cqtest` |
| `CQ_TEST_WORKDIR` | a fresh temporary directory |

The run prints its work directory. Logs, sync summaries, the rendered configs
and the SQLite and DuckDB files stay there for inspection.
