---
runs: 3
max_turns: 8
allowed_tools: [Read, Glob, Grep, Skill]
tags: [cloudquery-cli]
---

Write me a Postgres query that finds duplicate rows in an `orders` table, where a duplicate means the same `customer_id` and `placed_at` appear more than once.
