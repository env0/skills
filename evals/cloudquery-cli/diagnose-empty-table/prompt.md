---
runs: 3
max_turns: 12
allowed_tools: [Read, Glob, Grep, Skill]
tags: [cloudquery-cli]
---

My CloudQuery sync finished without an error at the end, but `aws_iam_users` has zero rows in the database. Does that mean this account really has no IAM users?
