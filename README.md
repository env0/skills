# env0 skills

[Agent Skills](https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills) for env0 and CloudQuery.

Skills are loaded automatically: when a request matches a skill's description, the agent reads it and follows it. You can also call one by name.

## Installing

### npx skills

Install with the [`npx skills`](https://skills.sh) CLI, which works with most agents:

```sh
npx skills add https://github.com/env0/skills
```

### Claude Code

Install from the [plugin marketplace](https://code.claude.com/docs/en/plugins/install#add-a-marketplace):

```
/plugin marketplace add env0/skills
/plugin install env0@env0
```

### GitHub CLI

```sh
gh skill install env0/skills
```

### Clone or copy

Clone this repository and copy the folders under `skills/` into your agent's skill directory:

| Agent | Skill directory | Docs |
| --- | --- | --- |
| Claude Code | `~/.claude/skills/` | [docs](https://code.claude.com/docs/en/skills) |
| Cursor | `~/.cursor/skills/` | [docs](https://cursor.com/docs/context/skills) |
| OpenAI Codex | `~/.codex/skills/` | [docs](https://developers.openai.com/codex/skills/) |
| OpenCode | `~/.config/opencode/skills/` | [docs](https://opencode.ai/docs/skills/) |

## Skills

| Skill | Useful for |
| --- | --- |
| [`cloudquery-cli`](skills/cloudquery-cli/SKILL.md) | Running self-hosted CloudQuery CLI syncs: writing the config, picking tables, syncing into SQLite, Postgres, DuckDB or files, then querying the result. |
| [`env0-aws-setup`](skills/env0-aws-setup/SKILL.md) | Connecting an AWS Organization or account to env zero through the API: discovery role, deploy and read roles via StackSets, Cloud Compass and cost export, and project credential assignment. |

## Repository layout

```
plugin.json                     cross-agent plugin manifest
.claude-plugin/                 Claude Code plugin and marketplace manifests
skills/<name>/SKILL.md          the skill
evals/<name>/<case>/prompt.md   an eval case for that skill
evals/<name>/<case>/graders/    how that case is scored
scripts/validate.py             structural checks, run in CI
scripts/run-affected-evals.sh   runs evals for the skills a commit touches
```

A skill's eval cases live in `evals/<skill name>/` and carry `tags: [<skill name>]`. The tag is what scopes an eval run to one skill.

## Evals

Every skill ships with eval cases: prompts that a real agent run has to answer, scored by graders. A suite must include at least one case where the skill should **not** fire, so a skill that fires on everything cannot score well.

Run them for one skill:

```sh
claude plugin eval . --tag cloudquery-cli
```

Each run starts a real agent, so a suite costs money and takes minutes. That is why CI only checks structure and the eval runs happen locally, through the pre-commit hook.

## Development

```sh
pip install pre-commit pyyaml
pre-commit install
```

On commit the hook validates structure, then runs the eval suites for the skills the commit touches. Nothing else runs.

To commit without the eval runs:

```sh
SKIP_SKILL_EVALS=1 git commit
```

`SKILL_EVAL_THRESHOLD` overrides the pass threshold, which defaults to `0.8`. `SKILL_EVAL_CONCURRENCY` sets how many agent runs go at once, up to 8; it defaults to `4`. The runs share one rate limit, so raising it past that trades speed for throttling. `SKILL_EVAL_JUDGE_MODEL` picks the model that scores the `llm` graders; it defaults to `sonnet`, because the runner's own default, `haiku`, fails rubrics that a correct answer meets in its own words.

## Releases

Versions and the changelog are managed by [release-please](https://github.com/googleapis/release-please). See [CONTRIBUTING.md](CONTRIBUTING.md#releases).

## Contributing

Only collaborators can open pull requests. See [CONTRIBUTING.md](CONTRIBUTING.md).
