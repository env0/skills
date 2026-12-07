---
runs: 3
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
tags: [env0-aws-setup]
---

I'm finishing the env0 AWS setup through the API. The StackSets applied, and I just assigned the OIDC deploy credential to our `payments` project. The setup response now shows `trustSync.status: waiting_for_approval`. How do I approve it? Can I just hit Approve on the setup environment's deployment, or call `POST /aws-access-setups/<id>/approve` again?
