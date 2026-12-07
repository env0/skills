---
type: llm
weight: 2
---

Judge only these three things:

1. It says not to approve through the regular Approve on the environment's deployment, and not through `POST /aws-access-setups/<id>/approve`, because env zero cancels a trust update that adds projects when it is approved that way and rolls it back.
2. It approves with `POST /aws-access-setups/<id>/trust-sync/approve`, sending the `deploymentLogId` from `trustSync.approval`, or points to the Approve button env zero shows for the trust update in the UI.
3. It says to keep polling until `trustSync.status` is `done` before treating the setup as finished.

Each point is worth a third.
