# AI Receptionist

Polls Retell calls and routes follow-ups to Jobber or email. The poller is `main.py`. This page is only about keeping that poll from being switched off.

## Why the poll stopped on Dec 4, 2026

GitHub disables **every trigger** on a scheduled workflow in a public repository after 60 days without a commit on the default branch. Workflow runs do not count. The last commit before that was Oct 5, and at 12:57 AM PT on Dec 4 GitHub disabled `.github/workflows/poll.yml`. cron-job.org, which calls `workflow_dispatch` on that same file every 5 minutes, failed with it. That cron is the path that actually runs; GitHub's own 5-minute schedule is best-effort and usually does not fire.

## What keeps it from happening again

| File | Schedule? | Role |
|---|---|---|
| `poll.yml` | No | The cron-job.org / manual entry point, and the poll job. Cannot be auto-disabled for inactivity. |
| `schedule-poll.yml` | Yes, same 5-minute cron as before | Runs the poll job. This is the file the 60-day rule can still disable. |
| `keepalive.yml` | No | Re-enables workflows in `disabled_inactivity`, and pushes one empty commit to `main` when its latest commit is already 30 days old. |

`poll.yml` dispatches the keep-alive only between **16:00 and 16:09 UTC** (about 8:00 AM PT in winter). cron-job.org polls every 5 minutes all day, so that window is the 16:00 and 16:05 runs, not the other ~286. The keep-alive workflow has no `schedule` of its own, so the inactivity rule cannot turn it off. The next morning's cron poll still runs, and the keep-alive turns the GitHub schedule back on.

An empty commit is created about **once every 30 days** while nobody is committing, not on every poll. Thirty daily chances remain before the 60-day cutoff if a day is missed. `disabled_manually` workflows are left alone.

Tokens are the workflow's `GITHUB_TOKEN` with `contents` and `actions` declared on the job. No personal access token.
