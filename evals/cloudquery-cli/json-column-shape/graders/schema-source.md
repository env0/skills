---
type: regex
target: last_message
pattern: "cloudquery tables[\\s\\S]{0,120}--format json|api\\.cloudquery\\.io/plugins/[\\s\\S]{0,80}/tables/"
match: contains
weight: 1
---
