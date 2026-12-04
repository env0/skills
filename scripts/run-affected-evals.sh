#!/usr/bin/env bash
# Run the eval suite for every skill touched by the staged changes.
#
# Each case is tagged with the skill it covers, so one `claude plugin eval`
# run per affected skill is enough. Skills nobody touched are not run.
#
# Set SKIP_SKILL_EVALS=1 to skip. These are real agent runs: they cost money
# and take minutes, which is why CI does not run them.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

THRESHOLD="${SKILL_EVAL_THRESHOLD:-0.8}"
CONCURRENCY="${SKILL_EVAL_CONCURRENCY:-4}"
JUDGE_MODEL="${SKILL_EVAL_JUDGE_MODEL:-sonnet}"

if [ "${SKIP_SKILL_EVALS:-0}" = "1" ]; then
  echo "skill evals skipped (SKIP_SKILL_EVALS=1)"
  exit 0
fi

if ! command -v claude >/dev/null 2>&1; then
  echo "claude CLI not found - install it from https://claude.com/claude-code" >&2
  exit 1
fi

affected=""
for path in "$@"; do
  case "$path" in
    skills/*/* | evals/*/*)
      skill="${path#*/}"
      skill="${skill%%/*}"
      case " $affected " in
        *" $skill "*) ;;
        *) affected="$affected $skill" ;;
      esac
      ;;
  esac
done

if [ -z "${affected// /}" ]; then
  echo "no skills affected"
  exit 0
fi

status=0
for skill in $affected; do
  if [ ! -d "evals/$skill" ]; then
    echo "no eval suite for $skill - add one under evals/$skill/" >&2
    status=1
    continue
  fi
  echo "running evals for $skill (threshold $THRESHOLD, concurrency $CONCURRENCY, judge $JUDGE_MODEL)"
  claude plugin eval . \
    --tag "$skill" \
    --threshold "$THRESHOLD" \
    --concurrency "$CONCURRENCY" \
    --judge-model "$JUDGE_MODEL" \
    --trust-plugin \
    --allow-tools WebFetch \
    --no-publish || status=$?
done

exit $status
