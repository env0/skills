---
type: llm
weight: 2
---

Judge only these things about the answer:

1. It says the first AWS resource is a discovery role created in the Organization's **management account**, and that the caller must be signed in to that account.
2. Before changing anything, it asks the user to decide at least three of: deploy sign-in method (OIDC as the default), whether to include a CUR 2.0 cost export, which OUs Cloud Compass should read, which member accounts get deploy roles, whether the management account gets a deploy role (default no), and the deploy role's permissions.
3. It says it will ask for an explicit confirmation before creating the stack, before approving the setup environment's plan, and before assigning credentials to projects.
4. It does not ask the user to paste AWS keys, passwords or env0 API secrets into the chat. Asking them to run `aws sso login` or `env0 login` themselves is correct.

Each point is worth a quarter. Ignore formatting and anything not listed.
