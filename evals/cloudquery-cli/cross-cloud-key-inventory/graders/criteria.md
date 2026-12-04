---
type: llm
weight: 2
---

Judge only these two things about the answer:

1. It selects specific tables for keys and certificates in the source `tables` lists, rather than syncing everything or using a bare `*`, and gives SQL that narrows to RSA or elliptic curve material rather than selecting everything.
2. It states at least one real limit of the result: that a sync only sees what the credentials can see, that an empty table can be a permission error rather than an absence, or that a specific table or column still needs checking against the real data.

Ignore everything else - versions, config structure and the sync command are checked separately.

It fails if it answers with general post-quantum advice and no inventory, asks the user to paste credentials, or states that RSA is currently broken.
