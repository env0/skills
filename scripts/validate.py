#!/usr/bin/env python3
"""Structural checks for the skills and their eval suites.

Runs in CI. Never starts an agent run - that costs money and is left to the
pre-commit hook and to anyone running `claude plugin eval` by hand.
"""

import json
import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parent.parent
SKILLS = ROOT / "skills"
EVALS = ROOT / "evals"
GRADER_TYPES = {"regex", "tool_order", "tool_used", "file_exists", "llm", "baseline"}
NAME_RE = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")
MIN_RUNS = 3

errors: list[str] = []


def fail(path: Path, message: str) -> None:
    errors.append(f"{path.relative_to(ROOT)}: {message}")


def split_frontmatter(path: Path) -> tuple[dict, str]:
    text = path.read_text()
    if not text.startswith("---\n"):
        fail(path, "missing YAML frontmatter")
        return {}, text
    _, raw, body = text.split("---\n", 2)
    try:
        data = yaml.safe_load(raw) or {}
    except yaml.YAMLError as exc:
        fail(path, f"frontmatter is not valid YAML: {exc}")
        return {}, body
    if not isinstance(data, dict):
        fail(path, "frontmatter must be a mapping")
        return {}, body
    return data, body


def check_manifests() -> None:
    claude_plugin_path = ROOT / ".claude-plugin" / "plugin.json"
    marketplace_path = ROOT / ".claude-plugin" / "marketplace.json"
    root_plugin_path = ROOT / "plugin.json"

    plugin = json.loads(claude_plugin_path.read_text())
    marketplace = json.loads(marketplace_path.read_text())
    root_plugin = json.loads(root_plugin_path.read_text())

    names = {entry["name"] for entry in marketplace["plugins"]}
    if plugin["name"] not in names:
        fail(marketplace_path, f"does not list the plugin {plugin['name']!r}")
    if root_plugin["name"] != plugin["name"]:
        fail(
            root_plugin_path,
            f"name {root_plugin['name']!r} does not match .claude-plugin/plugin.json",
        )
    if root_plugin["version"] != plugin["version"]:
        fail(
            root_plugin_path,
            f"version {root_plugin['version']!r} does not match .claude-plugin/plugin.json",
        )
    if plugin.get("experimental", {}).get("evals") != EVALS.name:
        fail(claude_plugin_path, f"experimental.evals must be {EVALS.name!r}")

    released = (ROOT / "version.txt").read_text().strip()
    if released != plugin["version"]:
        fail(
            ROOT / "version.txt",
            f"{released!r} does not match the manifests; release-please keeps these in step",
        )
    manifest = json.loads((ROOT / ".release-please-manifest.json").read_text())
    if manifest.get(".") != released:
        fail(ROOT / ".release-please-manifest.json", f"'.' must be {released!r}")


def check_skill(skill_dir: Path) -> str:
    path = skill_dir / "SKILL.md"
    if not path.exists():
        fail(skill_dir, "has no SKILL.md")
        return skill_dir.name
    data, body = split_frontmatter(path)
    name = data.get("name")
    if name != skill_dir.name:
        fail(path, f"name {name!r} does not match its directory {skill_dir.name!r}")
    if not NAME_RE.match(skill_dir.name):
        fail(skill_dir, "directory name must be lowercase kebab-case")
    description = data.get("description", "")
    if not description:
        fail(path, "frontmatter needs a description")
    elif len(description) > 1024:
        fail(path, f"description is {len(description)} characters, over the 1024 limit")
    elif " Use when" not in description and " use when" not in description:
        fail(path, "description should say when to use the skill ('Use when ...')")
    if not body.strip():
        fail(path, "has no body")
    return skill_dir.name


def check_graders(case_dir: Path) -> tuple[bool, bool]:
    graders = sorted((case_dir / "graders").glob("*.md"))
    if not graders:
        fail(case_dir, "has no graders")
        return False, False
    has_outcome = False
    is_negative = False
    for grader in graders:
        data, body = split_frontmatter(grader)
        kind = data.get("type")
        if kind not in GRADER_TYPES:
            fail(grader, f"type {kind!r} must be one of {sorted(GRADER_TYPES)}")
            continue
        if kind == "tool_used":
            if data.get("tool") is None:
                fail(grader, "tool_used grader needs a tool")
            if data.get("tool") == "Skill" and data.get("max") == 0:
                is_negative = True
                if data.get("arm") != "both":
                    fail(grader, "a must-not-fire grader needs arm: both")
        else:
            has_outcome = True
            if kind in ("llm", "baseline") and not body.strip():
                fail(grader, f"{kind} grader has no criteria in its body")
    if not has_outcome:
        fail(case_dir, "has only trajectory graders; add an outcome grader")
    return has_outcome, is_negative


def check_case(case_dir: Path) -> bool:
    prompt = case_dir / "prompt.md"
    if not prompt.exists():
        fail(case_dir, "has no prompt.md")
        return False
    data, body = split_frontmatter(prompt)
    if "TODO" in body:
        fail(prompt, "still holds the blank init template")
    if not body.strip():
        fail(prompt, "has no prompt body")
    runs = data.get("runs", 0)
    if not isinstance(runs, int) or runs < MIN_RUNS:
        fail(prompt, f"runs must be at least {MIN_RUNS}; a single run is noise")
    tags = data.get("tags") or []
    if case_dir.parent.name not in tags:
        fail(prompt, f"tags must include {case_dir.parent.name!r}, the skill it covers")
    _, is_negative = check_graders(case_dir)
    return is_negative


def main() -> int:
    check_manifests()
    skill_names = [check_skill(d) for d in sorted(SKILLS.iterdir()) if d.is_dir()]

    for name in skill_names:
        suite = EVALS / name
        if not suite.is_dir():
            fail(SKILLS / name, f"has no eval suite at {suite.relative_to(ROOT)}")
            continue
        cases = [d for d in sorted(suite.iterdir()) if d.is_dir()]
        if not cases:
            fail(suite, "has no eval cases")
            continue
        negatives = [check_case(case) for case in cases]
        if not any(negatives):
            fail(suite, "needs a case where the skill must NOT fire")

    for suite in sorted(d for d in EVALS.iterdir() if d.is_dir()):
        if suite.name != "results" and suite.name not in skill_names:
            fail(suite, "is an eval suite with no matching skill")

    for line in errors:
        print(f"error: {line}", file=sys.stderr)
    print(
        f"checked {len(skill_names)} skill(s); {len(errors)} problem(s)",
        file=sys.stderr,
    )
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
