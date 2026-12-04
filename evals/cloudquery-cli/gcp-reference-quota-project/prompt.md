---
runs: 3
max_turns: 12
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
tags: [cloudquery-cli]
---

My CloudQuery GCP sync finished without an error and exited 0, but `gcp_kms_crypto_keys` has no rows. I already checked, and the Cloud KMS API is enabled on the project I am syncing. Where do I look next?
