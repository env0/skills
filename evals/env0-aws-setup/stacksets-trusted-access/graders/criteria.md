---
type: llm
weight: 2
---

Judge only these two things:

1. It explains that the command turns on CloudFormation StackSets trusted access for the **whole** AWS Organization, and asks for the user's go-ahead before running it.
2. After that, it calls the draft's `connect` endpoint again (`/aws-access-setups/deploy-role-drafts/<id>/connect`) rather than recreating the role or starting over.

Each point is worth half.
