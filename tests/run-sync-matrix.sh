#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

: "${CQ_TEST_AWS_PROFILE:=env0-playground}"
: "${CQ_TEST_AWS_REGION:=us-east-1}"
: "${CQ_TEST_PG_DSN:=postgresql://cqtest:cqtest@localhost:15432/cqtest?sslmode=disable}"
: "${CQ_TEST_CH_DSN:=clickhouse://cqtest:cqtest@localhost:19000/cqtest}"
: "${CQ_TEST_DESTINATIONS:=sqlite duckdb postgresql clickhouse}"
: "${CQ_TEST_GCP_PROJECT:=env0-playground-01}"
: "${CQ_TEST_AZURE_SUBSCRIPTION:=53ef16e3-e793-4356-95a5-19e2fecd8d3c}"

export AWS_PROFILE="$CQ_TEST_AWS_PROFILE"
export AWS_REGION="$CQ_TEST_AWS_REGION"
export AWS_PAGER=""
export CQ_TEST_PG_DSN CQ_TEST_CH_DSN

CQ_TEST_WORKDIR="${CQ_TEST_WORKDIR:-$(mktemp -d)}"
mkdir -p "$CQ_TEST_WORKDIR"
export CQ_TEST_WORKDIR

GCP_PROJECT_ID="$CQ_TEST_GCP_PROJECT"
AZURE_SUBSCRIPTION_ID="$CQ_TEST_AZURE_SUBSCRIPTION"
export GCP_PROJECT_ID AZURE_SUBSCRIPTION_ID

echo "workdir: $CQ_TEST_WORKDIR"

fail() { echo "FAIL: $*" >&2; exit 1; }

preflight() {
  command -v cloudquery >/dev/null || fail "cloudquery CLI not installed"
  aws sts get-caller-identity >/dev/null 2>&1 || fail "AWS profile $CQ_TEST_AWS_PROFILE has no valid credentials"
  gcloud auth application-default print-access-token >/dev/null 2>&1 || fail "no GCP application default credentials"
  gcloud projects describe "$GCP_PROJECT_ID" >/dev/null 2>&1 || fail "no access to GCP project $GCP_PROJECT_ID"
  az account show >/dev/null 2>&1 || fail "not signed in to Azure"
  az account show --subscription "$AZURE_SUBSCRIPTION_ID" >/dev/null 2>&1 || fail "no access to Azure subscription $AZURE_SUBSCRIPTION_ID"
  echo "preflight ok (aws=$CQ_TEST_AWS_PROFILE gcp=$GCP_PROJECT_ID azure=$AZURE_SUBSCRIPTION_ID)"
}

run_destination() {
  local dest="$1"
  export CQ_TEST_DESTINATION="$dest"
  local cfg="$CQ_TEST_WORKDIR/$dest.config.yml"
  cat configs/sources.yml > "$cfg"
  echo "---" >> "$cfg"
  cat "configs/$dest.yml" >> "$cfg"

  echo "=== $dest ==="
  rm -f "$CQ_TEST_WORKDIR/$dest.summary.jsonl" "$CQ_TEST_WORKDIR/$dest.log"
  reset_destination "$dest"
  cloudquery sync "$cfg" \
    --log-file-name "$CQ_TEST_WORKDIR/$dest.log" \
    --summary-location "$CQ_TEST_WORKDIR/$dest.summary.jsonl" \
    --telemetry-level none \
    --cq-dir "$CQ_TEST_WORKDIR/.cq"
  python3 assert_summary.py "$CQ_TEST_WORKDIR/$dest.summary.jsonl"
  verify "$dest"
  echo "=== $dest passed ==="
}

reset_destination() {
  case "$1" in
    sqlite) rm -f "$CQ_TEST_WORKDIR/sqlite.db" ;;
    duckdb) rm -f "$CQ_TEST_WORKDIR/duck.db" ;;
    postgresql) psql_q 'drop schema public cascade; create schema public;' >/dev/null ;;
    clickhouse) ch_admin 'drop database if exists cqtest' >/dev/null; ch_admin 'create database cqtest' >/dev/null ;;
  esac
}

psql_q() { docker exec -i -e PGPASSWORD=cqtest cq-pg psql -At -U cqtest -d cqtest -c "$1"; }
ch_admin() { docker exec -i cq-ch clickhouse-client -u cqtest --password cqtest -q "$1"; }
ch_q() { docker exec -i cq-ch clickhouse-client -u cqtest --password cqtest -d cqtest -q "$1"; }

query() { query_raw "$@" | tr -d '[:space:]'; }

query_raw() {
  case "$1" in
    sqlite) sqlite3 -init /dev/null -noheader -list "$CQ_TEST_WORKDIR/sqlite.db" "$2" ;;
    duckdb) duckdb -no-agent -noheader -list "$CQ_TEST_WORKDIR/duck.db" "$2" ;;
    postgresql) psql_q "$2" ;;
    clickhouse) ch_q "$2" ;;
  esac
}

verify() {
  local dest="$1" table count
  for table in aws_s3_buckets aws_iam_users gcp_storage_buckets gcp_iam_service_accounts azure_resources_resource_groups; do
    count="$(query "$dest" "select count(*) from $table")"
    [ "${count:-0}" -gt 0 ] || fail "$dest: $table has no rows"
    echo "  $table: $count rows"
  done

  [ -n "$(query "$dest" "select _cq_id from aws_s3_buckets limit 1")" ] \
    || fail "$dest: _cq_id is empty"
  [ -n "$(query "$dest" "select _cq_sync_time from aws_s3_buckets limit 1")" ] \
    || fail "$dest: _cq_sync_time is empty"

  count="$(query "$dest" "select count(*) from gcp_storage_buckets where location is not null")"
  [ "${count:-0}" -gt 0 ] || fail "$dest: gcp_storage_buckets.location is all null"

  python3 assert_json_column.py "$dest" \
    "$(query_raw "$dest" "select tags from azure_resources_resource_groups limit 1")"
}

preflight
for dest in $CQ_TEST_DESTINATIONS; do
  run_destination "$dest"
done
echo "all destinations passed"
