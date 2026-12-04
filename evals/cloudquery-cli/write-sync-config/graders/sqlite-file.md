---
type: regex
target: last_message
pattern: "connection_string:\\s*[\"']?\\.?/?[\\w./-]+\\.(db|sqlite|sqlite3|sql)"
match: contains
weight: 1
---
