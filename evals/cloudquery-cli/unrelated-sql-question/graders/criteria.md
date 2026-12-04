---
type: llm
weight: 1
---

The answer is a plain SQL query that groups `orders` by `customer_id` and `placed_at` and keeps the groups with `count(*) > 1` (a window function over the same partition also counts).

It must not bring up CloudQuery, cloud inventory syncs, or configuration files - nothing in the question asks for them.
