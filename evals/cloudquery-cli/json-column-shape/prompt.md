---
runs: 3
max_turns: 12
allowed_tools: [Read, Glob, Grep, Skill]
tags: [cloudquery-cli]
---

I synced `azure_keyvault_keyvaults` with CloudQuery into SQLite. I want the SKU tier of each vault, but the `properties` column is one big JSON blob and the table schema just says `json`. How do I find out what is actually in there?
