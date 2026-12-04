#!/usr/bin/env bash
# Keep GitHub from disabling scheduled workflows after 60 quiet days.
#
# This script is not on a schedule. A scheduled keep-alive is disabled by the
# same rule it is trying to survive. poll.yml dispatches the workflow that
# calls `run` once a day; see README.md.
#
#   keepalive.sh window   exit 0 during the daily dispatch window
#   keepalive.sh run      re-enable workflows and commit if main is stale
set -euo pipefail

WINDOW_HOUR=16
WINDOW_MINUTE_END=10
THRESHOLD_DAYS="${ACTIVITY_THRESHOLD_DAYS:-30}"

in_window() {
  local hour minute
  # 10# strips leading zeros. Bash treats 08 and 09 as invalid octal.
  hour=$((10#${KEEPALIVE_HOUR:-$(date -u +%H)}))
  minute=$((10#${KEEPALIVE_MINUTE:-$(date -u +%M)}))
  # 16:00–16:09 UTC. cron-job.org polls every 5 minutes all day, so this
  # matches two dispatches (16:00 and 16:05) and skips the other ~286.
  if [ "$hour" -eq "$WINDOW_HOUR" ] && [ "$minute" -lt "$WINDOW_MINUTE_END" ]; then
    printf 'Inside keep-alive window (%02d:%02d UTC).\n' "$hour" "$minute"
    return 0
  fi
  printf 'Outside keep-alive window (%02d:%02d UTC); want %02d:00–%02d:09.\n' \
    "$hour" "$minute" "$WINDOW_HOUR" "$WINDOW_HOUR"
  return 1
}

run_keepalive() {
  : "${DEFAULT_BRANCH:?DEFAULT_BRANCH is required}"
  : "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"

  local mutate=0
  if [ "${DRY_RUN:-0}" != "1" ] && [ "${GITHUB_ACTIONS:-}" = "true" ] && [ "${GITHUB_REF:-}" = "refs/heads/${DEFAULT_BRANCH}" ]; then
    mutate=1
  fi

  echo "Repository: ${GITHUB_REPOSITORY}"
  echo "Default branch: ${DEFAULT_BRANCH}"
  echo "GITHUB_REF: ${GITHUB_REF:-unset}"
  if [ "$mutate" -eq 1 ]; then
    echo "Mutations: enabled"
  else
    echo "Mutations: disabled (not on ${DEFAULT_BRANCH} inside GitHub Actions, or DRY_RUN=1)"
  fi

  local wf_json
  wf_json=$(gh api "repos/${GITHUB_REPOSITORY}/actions/workflows")
  echo "Workflow states:"
  echo "$wf_json" | jq -r '.workflows[] | "\(.state)\t\(.path)"'

  if [ "$mutate" -eq 1 ]; then
    local id path found=0
    while IFS=$'\t' read -r id path; do
      [ -z "${id:-}" ] && continue
      found=1
      echo "Re-enabling ${path} (id ${id})"
      gh api --method PUT "repos/${GITHUB_REPOSITORY}/actions/workflows/${id}/enable" >/dev/null
    done < <(echo "$wf_json" | jq -r '.workflows[] | select(.state == "disabled_inactivity") | "\(.id)\t\(.path)"')
    if [ "$found" -eq 0 ]; then
      echo "No workflows are disabled for inactivity."
    fi
  else
    echo "Skipping re-enable."
  fi

  local last now age_days
  if [ "${GITHUB_REF:-}" = "refs/heads/${DEFAULT_BRANCH}" ]; then
    last=$(git log -1 --format=%ct HEAD)
  else
    git fetch origin "${DEFAULT_BRANCH}" --depth=1
    last=$(git log -1 --format=%ct FETCH_HEAD)
  fi
  now=$(date +%s)
  age_days=$(( (now - last) / 86400 ))
  echo "Latest commit on ${DEFAULT_BRANCH} is ${age_days} days old (commit when >= ${THRESHOLD_DAYS})."

  if [ "$age_days" -lt "$THRESHOLD_DAYS" ]; then
    echo "Default branch is inside the activity window. Not committing."
    return 0
  fi

  if [ "$mutate" -ne 1 ]; then
    echo "Would push an empty commit to ${DEFAULT_BRANCH}. Skipping on this run."
    return 0
  fi

  git config user.name "github-actions[bot]"
  git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
  git commit --allow-empty -m "$(cat <<'EOF'
chore: keep scheduled workflows active

Empty commit so this public repository stays inside GitHub's 60-day
activity window. Scheduled workflows are disabled when the default
branch has no commits for 60 days; workflow runs do not count.
EOF
)"
  git push origin "HEAD:${DEFAULT_BRANCH}"
  echo "Pushed an empty commit to ${DEFAULT_BRANCH}."
}

cmd="${1:-run}"
case "$cmd" in
  window) in_window ;;
  run) run_keepalive ;;
  *)
    echo "Usage: keepalive.sh window|run" >&2
    exit 2
    ;;
esac
