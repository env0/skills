---
name: cloudquery-cli
description: Run self-hosted CloudQuery CLI syncs - write the source and destination config, pick tables, sync cloud and SaaS data into Postgres, SQLite, DuckDB or files, then query it. Use when asked to pull cloud inventory, build an asset or security inventory, run or debug a cloudquery sync, write a CloudQuery config file, or query data CloudQuery produced.
---

# Self-hosted CloudQuery CLI

CloudQuery extracts data from cloud providers and SaaS tools into a database you control. The CLI runs on the user's machine or in their CI: no CloudQuery-hosted infrastructure holds the data.

Use this skill to go from a question about someone's cloud estate to a local database that answers it.

## Before you start

1. Check the CLI is installed: `cloudquery --version`. If it is missing, install it the way that suits the user's machine:
   - macOS and Linux: `curl -fsSL https://cloudquery.io/install.sh | sh`, or `brew install cloudquery/tap/cloudquery` where Homebrew is already set up.
   - Windows: download `cloudquery_windows_amd64.exe` from https://www.cloudquery.io/download and rename it to `cloudquery.exe`. There is no install script.
   - Anywhere Docker runs: `docker pull ghcr.io/cloudquery/cloudquery:latest`. In a container, sign-in uses `CLOUDQUERY_API_KEY` rather than a browser.
   - GitHub Actions: the `cloudquery/setup-cloudquery` action, not a shell script.
2. Make sure a CloudQuery session is active. Check this before every sync, and check it before you log in. `cloudquery switch` with no argument prints the current team and the teams available to you, and exits 0 when a session is already active. Run `cloudquery login` only when that check fails. `login` opens a browser, so running it on an already signed-in machine interrupts the user for nothing.
   `login` also needs a terminal. In a non-interactive shell - an agent's shell, a script, a pipe - it exits 0, prints nothing and writes no session. Its exit code proves nothing; only `cloudquery switch` does. Run `cloudquery switch` again after any `login` to confirm the session exists.
   Paid tables are the default, not an upgrade. Nearly every table in a large integration such as AWS is paid; the handful that are not hold reference data such as `aws_regions` and `aws_ec2_instance_types`, nothing about the user's own resources. So there is no useful inventory without a signed-in account. If the user has no CloudQuery account, say so before writing a config rather than after an empty sync.
   Where there is no terminal - CI, containers, an agent's own shell - set `CLOUDQUERY_API_KEY` instead of running `cloudquery login`.
3. Know what credentials the clouds in scope need. CloudQuery reuses the cloud CLIs' own credentials; read-only permissions are enough. `references/aws.md` and `references/gcp.md` beside this file carry what earlier runs learned the hard way about those two; for anything else, read the integration's own authentication page in the hub docs (below). Azure takes `az login` for a one-off run, or a service principal (`AZURE_TENANT_ID`, `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET`) for scheduled syncs.

   Do not go hunting for credential files, and do not stop when you cannot find any. Credentials are verified against the finished config, in "Check the connection" below, and that check belongs to whoever runs the sync. If you have no shell - no way to run `cloudquery`, `aws` or `gcloud` - still write the config and the queries, and say plainly which commands the user has to run and in what order. An answer with a working config in it is useful; an answer that stops at "I could not find your credentials" is not.

Never ask the user to paste credentials, and never print or store them. Put secrets in environment variables and reference them from the config as `${VAR}`.

## Write the config

A config file is a multi-document YAML: one document per source and one per destination, separated by `---`. Every source lists the destinations it writes to by name.

```yaml
kind: source
spec:
  name: aws
  path: cloudquery/aws
  version: "v36.0.1"
  tables:
    - aws_ec2_instances
    - aws_s3_buckets
  destinations: ["sqlite"]
  # spec: {}   # integration-specific settings, e.g. regions or accounts
---
kind: destination
spec:
  name: sqlite
  path: cloudquery/sqlite
  version: "v2.15.1"
  spec:
    connection_string: ./db.sql
```

Rules that matter:

- `name` is a local label. `path` is the integration. `destinations` matches destination `name` values, not paths.
- Leave `registry` out. It defaults to `cloudquery`, which is what you want; set it only for a `local`, `grpc` or `docker` integration.
- Pin `version` explicitly, and resolve it live rather than from memory - every version in this file ages the moment it is written:

  ```bash
  curl -s https://api.cloudquery.io/plugins/cloudquery/source/aws | python3 -c "import json,sys; print(json.load(sys.stdin)['latest_version'])"
  ```

  The same path with `destination` in place of `source` resolves a destination's version.
- Read the integration's own docs before you write its nested `spec:`. This skill deliberately carries no per-integration field names: they change, they differ between integrations, and the hub serves the current ones. Guessing a field name produces a config that validates and syncs the wrong scope.

  ```bash
  curl -s https://api.cloudquery.io/plugins/cloudquery/source/aws/versions/v36.0.1/docs
  ```

  The pages come back as markdown under `items[].content`: authentication, the integration's own `spec` fields, table options, multi-account setup. Swap `source` for `destination` and the name and version for the ones you are configuring. More on this under "Read the schema before you plan the sync".
- The top-level `spec:` holds CloudQuery's own settings; the nested `spec:` inside it holds the integration's settings. Mixing them up is the most common config mistake.
- `tables` accepts wildcards (`aws_ec2_*`) and `skip_tables` removes from that set. Listing a child table pulls its parent in, but not the other way round: since CLI v6.0.0 `skip_dependent_tables` defaults to `true`, so a sync returns the tables you asked for and nothing else. List the children you want, or match them with a wildcard. Set `skip_dependent_tables: false` only deliberately - it syncs every descendant, and each child row costs an API call per parent row.
- Every source in a run needs a unique `name`, and two sources must not fetch the same account, region and table. Sources that collide overwrite and delete each other's rows, which looks like empty or duplicated tables rather than an error.
- The nested `spec:` is also where the scope lives, and its default is wider than most people expect: an integration that can see several regions, projects, accounts or subscriptions syncs all of them unless you narrow it. Narrow it, or say which scope your numbers cover. The field that does it is named differently in every integration, so read the integration's own docs for it (below) - do not copy a field name from another config or from memory.
- `${ENV_VAR}` is interpolated from the environment. `${file:./path/to/secret}` substitutes a file's contents, and `${time:5 days ago}`, `${time:now}` or `${time:2026-01-01}` substitute timestamps; `${time:now|2006-01-02}` reformats one with a Go layout. Multi-line JSON, such as a GCP service account key, needs the YAML block form: a `|` on the field and the `${VAR}` indented on the next line.

`cloudquery init --source aws --destination sqlite` writes a starting config non-interactively. `cloudquery init` on its own needs a login.

When you hand a config to someone, hand them the `cloudquery test-connection` command with it. A config that has never been tested is a guess.

## Check the connection

Always run this after you write or change a config, and before the first sync. One command checks every credential in it - the cloud ones and the destination's - without fetching a row:

```bash
cloudquery test-connection config.yml
```

It prints one line per integration, `Success` or `Failure` with a reason, and exits non-zero if any line failed. Read the lines rather than the exit code: the reason on a failing line says whether the credential was refused or the check could not run at all, and those need different responses.

## Read the schema before you plan the sync

Syncing everything is slow and expensive in API calls. Start from the question, not from the integration.

Two ways to read a table's schema. Neither needs a sync to have run, and neither needs credentials.

**From a question to a table list.** Table names are the only index, and they carry the provider's vocabulary, not yours: search several words (`kms`, `key`, `certificate`, `ssl`) rather than one. Page the list once into a file, then grep it offline:

```bash
for n in 1 2 3 4 5; do
  curl -s "https://api.cloudquery.io/plugins/cloudquery/source/aws/versions/v36.0.1/tables?page=$n&per_page=100"
done > aws-tables.json
grep -oE '"name":"aws_[a-z0-9_]*(kms|certificate|key)[a-z0-9_]*"' aws-tables.json | sort -u
```

Then fetch the few that match for their columns. Do not read a thousand names by hand, and do not assume a table exists because the resource does.

**The hub API, for one table.** No config, no download, no login:

```bash
curl -s https://api.cloudquery.io/plugins/cloudquery/source/aws/versions/v36.0.1/tables/aws_ec2_instances
```

`.../versions/<version>/tables` lists them instead, 100 per page with `?page=N&per_page=100`; the list carries names and `is_paid` but no columns, so fetch the table itself for those. There is no name filter, so page through or go straight to the table you want. Prefer this when you need one or two tables.

**The CLI, for everything in a config.** This downloads the integration the first time, which is slow; after a sync has run it is already cached under `.cq`, so it costs nothing:

```bash
cloudquery tables config.yml --format json --filter all --output-dir ./cq-docs
```

It writes `./cq-docs/<source name>/__tables.json` - a file, not stdout. Either way, each table carries:

- `columns` - name, type, and the primary key flags.
- `is_paid` - whether the table needs a signed-in account. Nearly all of them do.
- `permissions_needed` - the exact provider permissions, e.g. `kms:ListKeys`. This is the first thing to check when a table comes back empty.
- `description` - a link to the provider API reference the table was built from.
- `relations` - child tables. A sync does NOT pull them in unless they are listed, because `skip_dependent_tables` defaults to `true`. Most tables are children: in a large integration such as AWS the top-level tables are a minority of the total, so a plan built from the top-level names alone misses most of the data.

The API response adds `sensitive_columns`, which the CLI output does not carry.

Use `--filter spec` to limit the output to the tables the config already selects.

The hub also serves each integration's prose documentation, which no CLI command prints:

```bash
curl -s https://api.cloudquery.io/plugins/cloudquery/source/aws/versions/v36.0.1/docs
```

That returns the pages as markdown under `items[].content` - authentication, the integration's own `spec` fields, table options, multi-account setup. Read it before writing the nested `spec:` for an integration you have not configured before, instead of guessing field names. The same path works for a destination: `.../destination/postgresql/versions/v8.19.0/docs`.

## JSON columns have a schema - read it

A `json` column's type is just `json`, so the database schema tells you nothing about what is inside. Do not guess the keys. `__tables.json` carries the shape in the column's `type_schema`, a JSON string you parse a second time:

```bash
python3 -c "
import json
tables = {t['name']: t for t in json.load(open('./cq-docs/azure/__tables.json'))}
for c in tables['azure_keyvault_keyvaults']['columns']:
    if c['type'] == 'json' and c.get('type_schema'):
        print(c['name'], json.loads(c['type_schema']))
"
```

For `azure_keyvault_keyvaults.properties` that yields `accessPolicies`, `networkAcls`, `enableRbacAuthorization` and the rest, each with its type.

Two things to know before you rely on it:

- The keys inside the JSON follow the provider's API model, not the snake_case of the columns, and the convention differs per provider - AWS uses `RenewalStatus`, Azure uses `accessPolicies`. Copy the key from `type_schema`; do not convert it.
- Coverage is not complete. Every Azure `json` column carries a `type_schema`; about four in five AWS ones do. A leaf value of `"json"` means the shape was not resolved either.

Where `type_schema` is missing, fall back to the table's `description` URL and to a real row: `SELECT <column> FROM <table> LIMIT 1`.

The markdown format does not include `type_schema`. Use `--format json` when an agent is going to write the queries.

## Run the sync

```bash
cloudquery sync config.yml
```

Useful flags:

- `--log-console --log-level debug` when something fails; the default writes to `cloudquery.log` instead. Debug logging can print environment variables, so treat the log as secret-bearing: never paste it into a ticket, a PR or a chat without reading it first.
- `--tables-metrics-location metrics.txt` writes a live table of per-table duration, row count, errors and panics. This is how you find the one slow table in a sync that will not finish.
- `--summary-location summary.jsonl` appends a JSON summary per destination: resource counts, errors, warnings, duration. Read it instead of scraping the log. It appends across runs, so delete it first or read only the last lines; otherwise a second sync looks like twice the resources.
- `cloudquery validate-config config.yml` catches config errors without starting a sync.

## Before you upgrade an integration

Do not bump a pinned version and run the sync to see what happens. Check first:

```bash
cloudquery upgrade check config.yml --source aws --to v36.0.1
```

It compares the version in the config with the one you name, using your table selection and your destination's settings, and writes nothing. `--source` is only needed when the config has more than one source. It needs the same credentials as a sync.

The exit code is the part to act on:

- `0` - nothing to do: no schema change, or one that migrates automatically.
- `3` - action needed: a manual migration or rebuild, or selected tables that no longer exist in the new version.
- `4` - unknown: a destination or source could not be assessed.
- `1` - the check itself failed.

The report prints first either way, and names the destination's current `write_mode`, `pk_mode` and `migrate_mode`.

After upgrading, run `cloudquery migrate config.yml` to bring destination schemas forward. Under the default `migrate_mode: safe` a migration that would lose data fails with `failed to migrate source` rather than running; either switch that destination to `forced` or drop and re-sync the integration's tables.

## Destinations

- `cloudquery/sqlite` - a single file, best for one-off analysis and for anything the agent has to query itself.
- `cloudquery/postgresql` - the default for recurring syncs and for sharing.
- `cloudquery/duckdb` - local analytics over larger result sets.
- `cloudquery/file` - Parquet, JSON or CSV on disk or in object storage.

Three destination-spec fields decide what a sync does to data that is already there. All three sit at the top level of the destination `spec`, beside `name` and `version`, not in the nested integration `spec`.

- `write_mode`, default `overwrite-delete-stale`: rows the source no longer returns are DELETED after the sync. `overwrite` keeps them; `append` adds rows and removes nothing. The default is destructive by design - a resource that disappears from the cloud disappears from the table, so a table is a snapshot, not a history. Use `append` when you need the history, and expect duplicates.
- `migrate_mode`, default `safe`: only non-destructive schema changes are applied. Adding or removing a plain column passes. Adding or removing a primary-key or not-null column, or changing a column's type, is refused with an error instead of dropping the table. `forced` allows those, with data loss. Not every destination supports `forced`.
- `pk_mode`, default `default`: uses the source's primary keys. `cq-id-only` keys on `_cq_id` alone, which keeps rows the source keys would have collapsed.

Incremental syncs need `backend_options` on the source, pointing at a destination with `@@plugins.<destination name>.connection`. That is a reference to the running integration, not a database connection string. Incremental tables promise at-least-once delivery, so with `write_mode: append` you must de-duplicate yourself.

## Query the results

With SQLite:

```bash
sqlite3 db.sql "SELECT account_id, region, count(*) FROM aws_ec2_instances GROUP BY 1, 2;"
```

Every table carries CloudQuery's own columns: `_cq_id`, `_cq_parent_id`, `_cq_sync_time`, `_cq_source_name`. Join child tables to parents on `_cq_parent_id`.

Before you trust a query, confirm the shape of the data you assumed:

- `SELECT * FROM <table> LIMIT 1;` to see which columns exist.
- CloudQuery adds four Arrow extension types on top of the usual ones: `json`, `uuid`, `inet` (an IP address or CIDR) and `mac`. All four are binary underneath, so a destination without a native type for them hands back something that needs decoding before it compares as text.
- JSON columns are stored as text in SQLite. Take the key names from `type_schema`, extract with `->>`, and check a sample row.
- SQLite has no timestamp type either. `_cq_sync_time` lands there as ISO-8601 text (`2026-12-03T17:24:13.278161Z`), while Postgres, DuckDB and ClickHouse keep a real timestamp. Date arithmetic that works on one does not carry over.
- Lists are stored as text too; an empty list is the string `'[]'`, not `NULL`.
- The attribute you want may not be a column at all. Some tables carry a blob - a certificate PEM, say - that has to be parsed for the attribute, and some carry neither the attribute nor the blob, so the answer has to come from the provider API. Read the table's real columns before you plan a query around one.
- A column that exists can still be empty in every row, because the provider only fills it when asked. Checking the column list is not enough: `SELECT * FROM <table> LIMIT 1` is what tells you whether a column carries anything. `references/aws.md` and `references/gcp.md` name the cases that have bitten before.

Report what the data does not cover as well as what it does. A sync only sees what the credentials can see, and `skip_tables` or a failed table leaves silent gaps - check the sync summary's error and warning counts before presenting results as complete.

## When a sync fails

1. Read the summary: `source_errors`, `destination_errors`, `state_error`.
2. Permission errors are per-table. The sync continues and the table lands empty, so a zero row count is not proof of zero resources.
3. An empty table is as often a credential or enablement artifact as a true zero, and the two look identical from the row count. The error text is the only thing that tells them apart, and it is NOT in the summary or the metrics file - those carry counts. It is in `cloudquery.log`, or on the console with `--log-console`. That file appends across runs exactly as `summary.jsonl` does, so truncate it before a re-run or read only the current run's lines; otherwise you confirm a problem you already fixed.
4. Before you debug further, read the reference file for the cloud you are syncing - `references/gcp.md`, `references/aws.md` - and the integration's own docs. Each cloud has failure modes that no generic rule predicts: a check that passes while the table stays empty, a column that is never populated, a scope that is wider than you assumed.
5. A parent table can succeed while the child that holds the data fails, because the two are not always answered by the same API or the same project. Check the child table you actually queried, not the top-level one.
6. Rate limiting shows up as retries in the debug log. Lower `concurrency` - in the NESTED integration `spec:`, not the top-level source spec. `concurrency` was removed from the top-level spec in CLI v3.6.0, along with `table_concurrency`, `resource_concurrency`, `scheduler`, `backend` and `backend_spec`; at the top level they are now a hard validation error (`unknown field`). Parts of the published docs still show the old position.
7. Schema errors after an upgrade mean `cloudquery migrate` has not run.
