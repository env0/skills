# Contributing

## Only collaborators can open pull requests

Collaborators are the env0 team and the external contributors we invite. If you are not a collaborator, contribute with an issue. Do not open a pull request.

This is the same policy as our other repositories, for the same reasons:

- External pull requests are a supply chain risk.
- When an issue describes the problem clearly, our team can make a fix that is tested and released faster than a review of an external pull request.
- The most valuable contribution is a clear report, not the code change.

## Adding a skill

1. Write `skills/<name>/SKILL.md`. The frontmatter `name` must match the directory, and the `description` must say both what the skill does and when to use it - that sentence is the only thing Claude sees when deciding whether to load it.
2. Add eval cases under `evals/<name>/`. Each case needs `tags: [<name>]`, `runs: 3` or more, and at least one grader that scores the answer rather than the tool calls.
3. Include at least one case where the skill must not fire, with a grader of `type: tool_used`, `tool: Skill`, `max: 0`, `arm: both`.
4. Run `python3 scripts/validate.py` and `claude plugin eval . --tag <name>`.

The pre-commit hook does both for the skills you touched.

## What text earns its place

Every case runs twice, with the skill and without it, and reports the gap between them. That gap is the only evidence that a piece of text does anything. Treat it as the test of the text, not of the model:

- A case that scores the same in both arms measures nothing the skill added. Fix the case or delete the text it was meant to cover - a high score in both arms is not a pass, it is a case that cannot fail.
- Decide what gap would justify keeping a piece of text before you run the eval, not after you see the number. Writing the case first and the text second keeps that order honest.
- Prose that a script could enforce belongs in `scripts/validate.py` or the pre-commit hook instead, where it cannot be ignored or go stale.
- Per-integration facts - field names, table columns, CLI output - go stale on someone else's release schedule. Point at the live source instead, and keep in the skill only what the live source does not say.

A skill that loads reference files has a second problem: the files may never be opened. Nothing in the eval reports which files an agent read, so prove it through the answer. Write at least one case whose correct answer exists only in the reference file, and grade for a detail the model could not produce otherwise. `evals/cloudquery-cli/gcp-reference-quota-project` is the worked example: it asks about a failure whose diagnosis lives only in `references/gcp.md`, and grades for the `client=project:<id>` comparison that appears nowhere else.

## Pull requests

- Title: `feat: ...`, `fix: ...` or `chore: ...`, subject starting with an uppercase letter.
- Open it as a draft, and keep the body to a single sentence.

## Releases

[release-please](https://github.com/googleapis/release-please) handles versioning. It reads the commit titles on `main`, keeps a release pull request open with the next version and the changelog, and on merge tags the release and bumps `version.txt`, `plugin.json` and `.claude-plugin/plugin.json` together.

Do not edit those versions by hand - `scripts/validate.py` fails when they disagree.

Neither `npx skills` nor the Claude Code marketplace resolves by tag, so a release is a changelog for people, not an install target.
