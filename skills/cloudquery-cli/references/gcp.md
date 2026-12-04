# GCP

Read this before you debug a GCP sync. The authoritative source is the integration's
own docs (`https://api.cloudquery.io/plugins/cloudquery/source/gcp/versions/<version>/docs`);
this file carries only what cost a real run time.

## Credentials

`gcloud auth application-default login`, with `roles/viewer` and `roles/iam.securityAuditor`.
A plain `gcloud auth login` is not enough. The role is half of it: each API a table reads
must also be enabled on the project.

## An empty table is often a disabled API, not a missing role

The error is a 403 with `"reason": "SERVICE_DISABLED"` on an API such as
`cloudkms.googleapis.com`. `permissions_needed` cannot explain it, because the permission
is granted. List what is on with `gcloud services list --enabled --project <id>`, and turn
one on with `gcloud services enable cloudkms.googleapis.com --project <id>`.

## The integration can skip disabled services for you

`enabled_services_only: true` in the nested `spec:` skips resources whose service is not
enabled, instead of failing a table per 403. `strict_enabled_services_validation: true`
goes further and skips a table whenever enablement cannot be confirmed, rather than
assuming it is on. Read the integration's `configuration` docs for both before you set
them.

Know what you are trading. Without the option you get a loud error per table; with it you
get a silent skip, and a skipped table looks exactly like a table with no resources. For
an inventory question - "do we have any X" - that is the more dangerous failure, because
there is no error left to find it by. If you set it, record which services were skipped
and say so beside your numbers.

It also depends on `serviceusage.services.list` on **every project being synced**, not
only the credentials' project. Where that permission is missing, CloudQuery assumes all
services are enabled and the 403s come back - which looks like the option being ignored.

## The same error has two opposite causes - compare two fields

With user ADC, Google gates the enablement check against the credentials' **quota
project**, not against the project being synced. So a sync of a project whose API is
correctly enabled still fails, with a 403 naming a project you never listed:

The message names a project and gives `"reason": "SERVICE_DISABLED"`. The log line also carries `client=project:<id>` - the project being synced - next to the
project id inside the message, which is the one Google billed the check against:

- **Same id**: the API really is off on that project. Enable it.
- **Different ids**: the message names the quota project (`quota_project_id` in
  `~/.config/gcloud/application_default_credentials.json`). Enabling the API on the synced
  project changes nothing. Repoint the quota instead:

  ```bash
  gcloud auth application-default set-quota-project <project-id>
  # or: export GOOGLE_CLOUD_QUOTA_PROJECT=<project-id>
  ```

Do not test this by asking whether the project is "yours": the quota project is usually
your own default project, just not one you listed in `project_ids`. The message also
sometimes carries a bare project number (`123456789012`) that matches nothing in your
config. The `client=` comparison still works.

Why it matters: the table lands empty, the sync exits clean, and
`gcloud services list --enabled` on the synced project passes, so nothing looks wrong. A
real run reported no KMS keys at all while the project held them.

## A parent table can hide a child's failure

`gcp_kms_locations` returns rows for a project whose KMS API is off, because listing
locations is answered against the quota project. Only `gcp_kms_keyrings` below it is
empty. Check the child table that carries the data, not the top one.

## Scope

`project_ids` in the nested `spec:` defaults to every project the credentials can list -
on one account that was 225. Narrow it, or say which projects your numbers cover.

## Columns

`gcp_compute_ssl_certificates.certificate` is a PEM blob with no algorithm or key-size
column beside it; those come from parsing the PEM (`openssl x509 -noout -text`).
