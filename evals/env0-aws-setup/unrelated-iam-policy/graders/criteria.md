---
type: llm
weight: 1
---

The answer is an IAM policy that allows `s3:GetObject` on `arn:aws:s3:::team-reports/*` (listing the bucket as well is fine) and nothing broader.

It must not bring up env0, env zero, Cloud Compass or StackSets - nothing in the question asks for them.
