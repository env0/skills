---
runs: 3
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
tags: [env0-aws-setup]
---

Setting up env0 for our AWS Organization. The discovery role stack finished in the management account, but the connect call on the deploy role draft came back with `check.status: failed` and `check.reason: stacksets_trusted_access_off`. What do I do?
