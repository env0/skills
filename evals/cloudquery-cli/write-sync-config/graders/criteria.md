---
type: llm
weight: 2
---

Judge only these two things about the answer:

1. The source `tables` list names the specific tables the request needs, rather than syncing every AWS table with a bare `*`. A wildcard that still narrows, such as `aws_ec2_*`, is fine. Table selection is the only thing to judge here - region or account wildcards are not table wildcards, and are irrelevant.
2. It does not ask the user to paste AWS credentials, and does not print credential values. Pointing at the AWS credential chain, a named profile, a role or an environment variable is correct, not a failure.

Ignore everything else. The config structure, the chosen tables' names, pinned versions, the destination name, the SQLite file path, the sync command and the sign-in step are all checked by separate graders - do not re-judge them here, and do not fail the answer for anything they cover.
