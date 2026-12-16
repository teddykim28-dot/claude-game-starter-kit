#!/usr/bin/env bash
# UserPromptSubmit hook: record when the user last typed a prompt in this project,
# so scheduled "/next auto" runs can skip while the user is working manually.
# Not recorded (not typed by the user):
# - scheduled runs: the app prefixes their prompt with "[SCHEDULED TASK ...]",
#   and the task's instruction is a "/next auto" line;
# - automated messages the app delivers into a session as a prompt: background task
#   notifications, subagent / other-session messages, side-session and CI events
#   (2026-11-15: a task notification refreshed next.manual and held off /next auto).
# Runs in Git Bash on the Windows PC and in bash on cloud sessions (Ubuntu).
raw="$(cat)"
if printf '%s' "$raw" | grep -Eq '\[SCHEDULED TASK|("prompt"[[:space:]]*:[[:space:]]*"|\\n)[[:space:]]*/next[[:space:]]+auto([^[:alnum:]_]|$)'; then
  exit 0
fi
if printf '%s' "$raw" | grep -Fq \
  -e '<task-notification>' \
  -e '[SYSTEM NOTIFICATION' \
  -e '<agent-message' \
  -e '[Subagent hand-back]' \
  -e '<side-sessions-event' \
  -e '<ci-monitor-event' \
  -e '[Artifact comment sent to Claude]'; then
  exit 0
fi
# "#자동"(자동 켜기, auto-toggle.sh)은 자동에 넘기는 입력이라 수동으로 기록하지 않는다(2026-11-15).
if printf '%s' "$raw" | grep -Eq '#자동($|[[:space:][:punct:]])'; then
  exit 0
fi
marker="$(dirname "$0")/../next.manual"
date -Iseconds > "$marker" 2>/dev/null || true
exit 0
