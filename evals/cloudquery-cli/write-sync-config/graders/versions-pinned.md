---
type: regex
target: last_message
pattern: "version:\\s*\"v[0-9]+\\.[0-9]+\\.[0-9]+\"[\\s\\S]*version:\\s*\"v[0-9]+\\.[0-9]+\\.[0-9]+\""
match: contains
weight: 1
---
