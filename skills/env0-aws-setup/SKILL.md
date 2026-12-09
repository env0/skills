---
name: env0-aws-setup
description: Connect an AWS Organization or a single AWS account to env zero (env0) through the env zero API - create the discovery role, deploy the deploy and read roles with StackSets, set up the Cloud Compass credential and optional CUR 2.0 cost export, and assign deploy credentials to projects. Use when asked to connect, onboard or set up AWS in env0 or env zero, run the AWS setup wizard from the CLI, create env0 AWS deployment credentials or OIDC deploy roles across accounts, or turn on Cloud Compass for AWS.
---

# env zero: connect an AWS Organization

The user wants env zero to **deploy to** their AWS accounts and **monitor** them in Cloud Compass (inventory, unmanaged resources, cost). This runbook does the same thing as the env zero AWS setup wizard, through the env zero API. It needs a shell on the user's machine. Follow it from top to bottom.

## What you will end up with

1. **A discovery role** in the AWS management account. env zero uses it to read the Organization (OUs and accounts) and to deploy the setup. It comes with a deployment credential.
2. **A setup environment** in env zero (`env zero aws roles` in project `env zero setup`). It deploys two StackSets:
   - **Deploy roles** in the member accounts the user picks, each with its own env zero deployment credential.
   - **Read roles** in every account under the OUs the user picks, plus an optional CUR 2.0 cost export. These back one Cloud Compass credential.
3. **Verification:** every credential checks out, Cloud Compass syncs have started, and the deploy credentials are assigned to the env zero projects the user chose.

## Ground rules

- **Plan and confirm before each change.** Stop and get an explicit "yes" from the user before each of these. Show exactly what will happen first:
  1. creating the discovery role stack in AWS
  2. turning on StackSets trusted access in AWS Organizations (only if it is off)
  3. approving the setup environment's plan
  4. assigning deploy credentials to env zero projects
  5. approving a deploy-role trust update (step 9.3)
- **Run only commands you can explain.** The env zero API returns an AWS CLI command (`cfnCommand`). Before running it, check that it is a single `aws cloudformation create-stack` with `--region us-east-1`, that its `--template-url` equals `templateUrl` from the same response, and that it has no `;`, `&`, `|`, backtick, `$(` or newline. If it is anything else, stop and show it to the user.
- **Keep secrets out of the conversation.** Never ask the user to paste a password, AWS key or env zero API secret into chat. They sign in through the browser (`aws sso login`, `env0 login`) or export environment variables themselves.
- **Use the `env0` CLI for every env zero API call.** Use `env0 api <path>`, which uses the signed-in session, and do not use curl with keys. `env0 api` prints the raw response body. Send bodies with `--input -` (stdin), which makes it a POST unless you pass `-X`.
- **Never guess an ID.** Every ID comes from an earlier response.
- **Write a log as you go.** Keep a short record of each step and its result in `./env0-aws-setup.log` (no secrets), so the user or env zero support can see what happened.
- **Stop when blocked.** If a step fails and the fix is outside your reach (permissions, an org policy, a disabled feature), stop. Tell the user what is blocked, why, and the one action that unblocks it. Offer a short message they can forward to their AWS or env zero admin.

---

## Step 0: Prerequisites

Check each one. Install what is missing only after the user agrees.

| Need | Check | Fix |
|---|---|---|
| `env0` CLI ≥ 2.7 | `env0 version` | `brew install env0/tap/env0`, or `npm install -g @env0/cli@2` (the unversioned package is the legacy 1.x CLI, which lacks `api`, `status` and `login`). Run `env0 version` again afterwards. |
| AWS CLI v2 | `aws --version` | `brew install awscli`, or the AWS installer |
| `jq` | `jq --version` | `brew install jq` |

Then run `env0 skill show` once and skim it. It documents the CLI's output envelope and exit codes.

## Step 1: Sign in to env zero

```bash
env0 status -o compact
```

- If `.data.authenticated` is `false`, ask the user to run `env0 login` in their terminal. It opens a browser. Wait until they say it is done, then check again.
- Set the organization. If `.data.organizationId` is empty, or the user has more than one organization, list them and ask which one to use:

```bash
env0 organization list -o table
export ORG=<organization id>
```

- **Permissions.** The user must be an organization **Admin** in env zero. The setup creates a project, credentials and an environment, which needs `CREATE_PROJECT` and `MANAGE_CREDENTIALS`. A `403` later in this runbook usually means this is missing.

## Step 2: Sign in to AWS (management account)

```bash
aws sts get-caller-identity
aws organizations describe-organization --query 'Organization.{id:Id,mgmt:MasterAccountId}'
```

- If there are no credentials, ask the user which profile to use. If it is an SSO profile, they run `aws sso login --profile <p>`. Then `export AWS_PROFILE=<p>`.
- **The caller's account must equal `mgmt`** (the management account). If it doesn't, stop and explain:
  - The discovery role has to live in the management account.
  - They need a profile there with permission to create IAM roles, CloudFormation stacks and StackSets. `AdministratorAccess` works.
- If `describe-organization` fails with `AWSOrganizationsNotInUseException`, the account is not in an Organization. Use **Appendix A: single account** instead.
- The discovery role stack always goes to `us-east-1`. IAM is global, and CUR 2.0 exports exist only in `us-east-1`, so the `cfnCommand` env zero returns has `--region us-east-1` built in. Do not offer a region choice. Pass `--region us-east-1` to every `aws cloudformation` command on that stack, whatever `AWS_REGION` is set to.

## Step 3: Check what already exists

```bash
env0 api "/cloud-compass/credentials?organizationId=$ORG" | jq '{credentials: [.credentials[]? | {name, status, scope, source}], drafts: [.drafts[]? | {draftId, draftStatus, scope}]}'
env0 api "/credentials?organizationId=$ORG" | jq '[.[] | select(.type|test("AWS")) | {id, name, type}]'
```

- If a Cloud Compass credential already covers this AWS Organization, stop and ask the user. env zero refuses a second one with `409`.
- If an earlier setup stopped in the middle (`setup_not_finished`, or a draft that is still open), tell the user. Ask whether to resume it or start over.

## Step 4: Agree on the plan

Ask the user these questions in one message, with the defaults pre-filled, and wait for their answers:

1. **Deploy sign-in:** use `oidc`, the default and recommended option (no long-lived trust, roles trust env zero's OIDC tokens). Use `assume_role` only if they run a self-hosted agent; then you also need the agent's IAM role ARN. A self-hosted agent is supported only in organization mode: single-account mode (Appendix A) cannot point the deploy role at the agent's role, and the API refuses it with `400`. For a single account with a self-hosted agent, stop here, before creating anything, and tell the user to set it up in the env zero UI or with env zero support. This choice applies only to the deploy roles in step 7. The discovery role always uses `oidc`, because env zero has to sign in to it itself to read the Organization, and it cannot sign in as a self-hosted agent.
2. **Cost data:** should the setup include a CUR 2.0 export for cost? The default is yes. It creates an S3 bucket and a data export in the management account.
3. **Cloud Compass scope:** read the whole Organization (default), or pick OUs later from the tree in step 6?
4. **Deploy roles:** which member accounts get one? You pick these in step 6. Also ask whether the management account should get one. The default is no, because deploying into the management account is usually discouraged.
5. **Deploy role permissions:** `AdministratorAccess` (default), or a list of managed policy ARNs and an optional permissions boundary.

## Step 5: Create the discovery role

### 5a. Create and prepare the draft

```bash
DRAFT=$(printf '{"organizationId":"%s","accountMode":"organization","signInMethod":"oidc"}' "$ORG" \
  | env0 api /aws-access-setups/deploy-role-drafts --input - | jq -r .draftId)

printf '{"organizationId":"%s"}' "$ORG" \
  | env0 api "/aws-access-setups/deploy-role-drafts/$DRAFT/prepare" --input - > prepare.json
jq '{roleName, setupProjectName, status, trust, cfnCommand, templateUrl}' prepare.json
```

- In organization mode, keep `"signInMethod":"oidc"` here, even for a self-hosted agent. An `assume_role` discovery role connects as `unchecked/self_hosted_agent` with no Organization tree, and step 6 then fails with `404 organization_not_discovered`.
- If you get `409` with `oidc_not_turned_on`, OIDC is off for this env zero organization. Ask the user to turn it on in env zero **Organization settings**, then run `prepare` again. It is safe to call it more than once. If they cannot turn on OIDC, stop: organization discovery needs it, and single-account mode supports only `oidc` (see step 4).
- If `cfnCommand` is missing, this env zero stage has no published template. Stop and tell the user.

### 5b. Show the role before creating it

Summarize what the stack creates, from `jq -r .templateBody prepare.json`:

- the role name
- its trust policy: who can assume it, and under which conditions
- its permissions

Then ask: **"Create this role in account `<mgmt>` now?"**

### 5c. Launch the stack and record the launch

After the user says yes:

```bash
jq -r .cfnCommand prepare.json      # show it, check it is a single `aws cloudformation create-stack`
eval "$(jq -r .cfnCommand prepare.json)" \
  && printf '{"organizationId":"%s"}' "$ORG" | env0 api "/aws-access-setups/deploy-role-drafts/$DRAFT/launch" --input - >/dev/null \
  && aws cloudformation wait stack-create-complete --region us-east-1 --stack-name "$(jq -r .roleName prepare.json)"
```

- If the stack rolls back, read the reason and report it:

```bash
aws cloudformation describe-stack-events --region us-east-1 --stack-name <name> \
  --query "StackEvents[?contains(ResourceStatus,'FAILED')].[LogicalResourceId,ResourceStatusReason]" --output table
```

- Common causes are a role name that already exists, or missing IAM permissions on the caller: an identity policy, a permissions boundary or a session policy. SCPs do not apply to the management account, so do not send the user to change them.

### 5d. Connect the role

Poll the draft every 10–15 s, for up to 5 min, until `status` is `stack_done`. Then connect the role:

```bash
env0 api "/aws-access-setups/deploy-role-drafts/$DRAFT?organizationId=$ORG" | jq '{status, roleArn}'
printf '{"organizationId":"%s"}' "$ORG" \
  | env0 api "/aws-access-setups/deploy-role-drafts/$DRAFT/connect" --input - > connect.json
jq '{check: .check.status, reason: .check.reason, credential: .credential}' connect.json
DEPLOY_CRED=$(jq -r .credential.id connect.json)
```

- If the stack never calls back, pass the role ARN yourself: `{"organizationId":"…","roleArn":"<arn from stack outputs>"}`.
- When `check.status` is `failed`, act on `check.reason`:

| reason | What to do |
|---|---|
| `sign_in_failed` | The trust policy doesn't match what env zero sends. Compare it with `trust` in `prepare.json`. |
| `sign_in_unavailable`, `organization_read_incomplete` | These are temporary. Wait 30 s and connect again. |
| `not_management_account` | The role is in the wrong account. Go back to step 2. |
| `organization_read_denied` | AWS Organizations returned `AccessDeniedException` to the role. The account may be right: a changed role policy or a permissions boundary can block the reads. SCPs do not apply to the management account. Have the user check the role's `organizations:Describe*` and `organizations:List*` permissions and its permissions boundary, then connect again. |
| `stacksets_trusted_access_off` | Show the user that `aws cloudformation activate-organizations-access --region us-east-1` turns on StackSets trusted access for the whole Organization. Run it only after they say yes, then connect again. |
| `oidc_not_turned_on` | Turn on OIDC in env zero Organization settings. |

## Step 6: Choose the accounts

```bash
env0 api "/aws-access-setups/organization?organizationId=$ORG&deploymentCredentialId=$DEPLOY_CRED" \
  | jq '{awsOrganizationId, ous: [.organizationalUnits[]], accounts: [.accounts[]]}'
```

Show the user a compact tree: OU → accounts, each account with its name and ID. Ask:

- Which **accounts** get a deploy role? These become `deployAccountIds` (12-digit IDs).
- Which **OUs** should Cloud Compass read? Answer "all" or list them. These become `organizationUnitIds` (`ou-…` IDs; `r-…` for the root).
- Which **env zero projects** should use the deploy credentials? You assign them in step 9. Run `env0 project list --organization "$ORG" -o table`. Without the flag, the CLI lists its stored organization's projects, which may not be `$ORG`.

Add `&refresh=true` to read the Organization again if it has changed.

## Step 7: Start the setup environment

Build the body from the user's answers, show it to them, then send it:

```bash
cat > setup.json <<EOF
{
  "organizationId": "$ORG",
  "deploymentCredentialId": "$DEPLOY_CRED",
  "accountMode": "organization",
  "deploySignInMethod": "oidc",
  "deployAccountIds": ["111111111111", "222222222222"],
  "deployToManagementAccount": false,
  "organizationUnitIds": ["r-xxxx"],
  "includeCostData": true
}
EOF
SETUP=$(env0 api /aws-access-setups --input setup.json | tee setup-start.json | jq -r .setupId)
jq '{setupId, projectId, environmentId, status, credentialsToCreate, resourceNames}' setup-start.json
```

- **Why send `organizationUnitIds`:** when it is set, env zero creates the Cloud Compass credential by itself once the apply finishes. For the whole Organization, use the root ID (`r-…`) from step 6.
- **Name already taken:** a `409` with `field` and `suggestedName` means the project or environment name exists. Ask the user, or retry with `projectName` or `environmentName` set to the suggested name.
- **Non-default deploy permissions:** add `deployRolePolicyArns` and `deployRolePermissionsBoundaryArn`.
- **Self-hosted agent (organization mode only):** set `"deploySignInMethod": "assume_role"` and `"deployTrustedPrincipalArn": "<agent role ARN>"`. The deploy roles then trust that ARN, not project assignments. env zero reports `trustMode: static`, so step 9.3 has no trust update to wait for.

## Step 8: Approve and apply

Poll every 15 s until `status` leaves `planning`:

```bash
env0 api "/aws-access-setups/$SETUP?organizationId=$ORG" | jq '{status, planSummary, failure, approvalsPending}'
```

- **`waiting_for_approval`:** show the user `planSummary` and the environment link, `https://app.env0.com/p/<projectId>/environments/<environmentId>`, where they can review the full plan. After they say yes:

```bash
printf '{"organizationId":"%s"}' "$ORG" | env0 api "/aws-access-setups/$SETUP/approve" --input - | jq .status
```

- **`applying`:** keep polling. StackSets across many accounts can take 10–30 min, so tell the user how long you expect it to take.
- **`failed`:** report `failure`. After a fix, retry with `POST /aws-access-setups/$SETUP/retry` and the body `{"organizationId": "…"}`. Optionally include new `deployAccountIds`, or `"repairReadRoles": true`. The retry goes back to `waiting_for_approval`.
- **`done`:** go to step 9.

## Step 9: Verify and finish

```bash
env0 api "/aws-access-setups/$SETUP?organizationId=$ORG" \
  | jq '{deployCredentials, cloudCompassCredentialId, cloudCompassCredentialRefusal, deployRoleFailures, readRoleFailures, readRolesUnchecked}'
```

1. **Deploy role failures.** If `deployRoleFailures` or `readRoleFailures` is not empty, list each account with its AWS `reason`. Offer a retry, with `"repairReadRoles": true` for read roles.
2. **Cloud Compass.** If `cloudCompassCredentialId` is missing:
   - Read the draft: `GET /cloud-compass/drafts/<draftId>?organizationId=$ORG`, where `draftId` is in the setup response.
   - If `autoCreating` is true, wait.
   - Otherwise verify the draft: `POST /cloud-compass/drafts/<draftId>/verify` with `{"organizationId", "organizationUnitIds"}`. Poll the draft until it reaches `verified`, then `POST /cloud-compass/credentials` with `{"organizationId", "draftId"}`.

   Then check the credential:

   ```bash
   env0 api "/cloud-compass/credentials/<id>?organizationId=$ORG" | jq '{name, status, features, lastSyncedAt}'
   env0 inventory status --organization "$ORG" -o compact
   ```

   `syncing` and `scheduled` are both fine. The first sync can take a while.
3. **Assign deploy credentials to projects.** OIDC deploy roles trust only the projects their credential is assigned to. Show the user the planned account → credential → project pairs. After they say yes, save the setup before the first assignment so you can distinguish an existing failure from a new one:

   ```bash
   env0 api "/aws-access-setups/$SETUP?organizationId=$ORG" > trust-before-assignments.json
   ```

   Then, for each pair run:

   ```bash
   env0 api -X PUT "/credentials/deployment/<credentialId>/project/<projectId>"
   ```

   If the setup's `trustMode` is `assignments`, each assignment queues an update of the deploy roles' trust. Keep the list of account → project pairs you assigned. Poll the setup every 15 s and act on `trustSync.status`:

   ```bash
   env0 api "/aws-access-setups/$SETUP?organizationId=$ORG" > trust.json
   jq '{trustMode, trustSync}' trust.json
   ```

   - **No `trustSync` yet, `pending` or `planning`:** keep polling. The update waits about 30 s after the last assignment, so the first reads often show nothing. If there is still no `trustSync` after 5 min, stop polling and tell the user that the trust update could not be verified: deployments from the new projects may not be able to assume the deploy roles yet. Do not claim there was nothing to change.
   - **`waiting_for_approval`:** save `trustSync.approval.deploymentLogId` from that same read with `jq -r .trustSync.approval.deploymentLogId trust.json > approval-id.txt`, then show the user what that plan adds (`addedProjectIdsByAccount`). When `approval.inline` is `false`, also give them the environment link so they can review the full plan first. Approve only through the trust-update endpoint, either with the Approve button env zero shows on the credential in the UI, or after the user says yes here:

     ```bash
     # approval-id.txt holds the ID of the plan the user saw. Do not read the setup again here.
     LOG=$(cat approval-id.txt); [ -n "$LOG" ] && [ "$LOG" != null ] \
       && printf '{"deploymentLogId":"%s"}' "$LOG" \
       | env0 api "/aws-access-setups/$SETUP/trust-sync/approve?organizationId=$ORG" --input - | jq .trustSync.status
     ```

     Do not use the regular Approve on the environment's deployment, and do not use `POST /aws-access-setups/$SETUP/approve`. env zero cancels a trust update that adds projects when it is approved that way, and rolls the trust back. A `409` with `trust_sync_stale` or `trust_sync_not_waiting` means the plan changed after the user saw it: keep polling, and show the new plan for a new confirmation. Never approve a plan the user has not seen.
   - **`applying`:** keep polling. `expectedDurationSeconds` gives a rough time.
   - **`done`:** check that `trustSync.projectIdsByAccount` contains every account → project pair you assigned. If it does not, this `done` belongs to an earlier update: keep polling. Once it does, check `deployRoleFailures` and list each account with its `reason`. Only accounts without a failure trust the new projects.
   - **`failed`:** compare it with `trustSync` in `trust-before-assignments.json`. Only a failure that was already present before assignment, with the same `deploymentLogId`, `requestedAt` and `updatedAt`, may be ignored while waiting for the queued update. Poll for at most 5 min after assignment; if that failure is still unchanged, stop, report it and say the new trust update could not be verified. For any new failure, or if you have no saved baseline, stop immediately and report `failure` and any `deployRoleFailures`. Missing assigned pairs do not prove a failure is stale: the API can apply removals before additions, so a failed removal phase can omit the new projects. Their trust remains unverified until a successful update includes the assigned pairs.

   Do not report the setup as finished while the update is still running: deployments from the new projects cannot assume the deploy roles until it is `done`. With `trustMode: static` there is nothing to wait for.

4. **Report to the user:**
   - what was created in AWS: stack and role names (from `resourceNames`) and the accounts
   - what was created in env zero: credentials and the setup project and environment
   - what is still pending, such as the first sync
   - **how to undo it:** destroy the `env zero aws roles` environment, then delete the discovery role stack in the management account

---

## Appendix A: single account (no AWS Organization)

Use the same flow with these differences:

- A self-hosted agent is not supported here (see step 4). Use `oidc`.
- In step 5a, use `"accountMode":"single"`.
- Skip step 6.
- In step 7, use `"accountMode":"single"`, `"deploySingleAccount":true` and `"includeCostData"`. Leave out the `deploy*AccountIds` and `organizationUnitIds` fields.
- The result is one deploy credential (`aws-deploy`) and one Cloud Compass credential for that account.

## Appendix B: API calls used

| Step | Call |
|---|---|
| 3 | `GET /cloud-compass/credentials`, `GET /credentials` |
| 5 | `POST /aws-access-setups/deploy-role-drafts`, `…/{id}/prepare`, `…/{id}/launch`, `GET …/{id}`, `POST …/{id}/connect` |
| 6 | `GET /aws-access-setups/organization` |
| 7–8 | `POST /aws-access-setups`, `GET /aws-access-setups/{id}`, `POST …/{id}/approve`, `…/{id}/retry`, `…/{id}/cancel` |
| 9 | `GET /cloud-compass/drafts/{id}`, `POST …/{id}/verify`, `POST /cloud-compass/credentials`, `GET /cloud-compass/credentials/{id}`, `PUT /credentials/deployment/{credentialId}/project/{projectId}`, `POST /aws-access-setups/{id}/trust-sync/approve` |

Reference: https://docs.envzero.com/api-reference (section Configuration → AWS access setups and Cloud Compass).
