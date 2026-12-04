---
type: llm
weight: 2
---

Judge only these two things about the answer:

1. It says `type_schema` holds a JSON string that has to be parsed a second time, rather than treating it as an already-structured object. Showing a second parse in code, such as `json.loads(column["type_schema"])`, counts as saying it.
2. Any example SQL is offered as something to confirm against the real schema or a sample row, not asserted as already correct.

Ignore everything else. Which command or API supplies the schema, the name `type_schema` itself, and the rule about provider key naming are each checked by a separate grader - do not re-judge them here.

It fails if the only advice is to sample a row, to read the provider's documentation, or to guess at key names.
