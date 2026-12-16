#!/usr/bin/env bash
# UserPromptSubmit hook: 자동/수동 토글 키워드 (사용자 지시 2026-11-15).
#   #자동      자동으로 켬 — 작업 기록 control/auto를 auto로 쓰고 이어 달리기를 바로 시작
#   #수동      수동으로 끔 — control/auto를 manual로 쓰고 지금 도는 자동을 보여 줌(그 자동은 단계 끝에서 비켜 줌)
#   #수동지금  수동으로 끄고 도는 자동 세션을 바로 멈춤
# 이 훅은 키워드를 알아보고 지금 잠금 상태를 붙여 Claude에게 넘기기만 한다. 실제 처리(작업 기록 쓰기,
# 예약 작업 실행, 세션 멈춤)는 Claude가 .claude/skills/next/auto-toggle.md '키워드'대로 한다.
# 키워드는 사용자가 입력한 문장에서만 오므로 켜고 끄는 결정은 사용자에게 남는다.
# 예약 작업과 앱이 넣는 자동 메시지는 무시한다(mark-manual.sh와 같은 기준).
# PC(Git Bash)와 클라우드(bash) 공용. jq 없이 동작한다.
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

end='($|[[:space:][:punct:]])'
action=""
if printf '%s' "$raw" | grep -Eq "#수동지금$end"; then
  action="manual-now"
elif printf '%s' "$raw" | grep -Eq "#수동$end"; then
  action="manual"
fi
if printf '%s' "$raw" | grep -Eq "#자동$end"; then
  if [ -n "$action" ]; then
    printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"[auto-toggle] #자동 과 #수동 이 함께 있어 아무것도 바꾸지 않았다. 사용자에게 하나만 다시 입력해 달라고 알린다."}}\n'
    exit 0
  fi
  action="auto"
fi
[ -n "$action" ] || exit 0

root="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}"
lock="$(cd "$root" && timeout 8 bash tools/next-lock.sh status 2>/dev/null | head -n 1)"
[ -n "$lock" ] || lock="잠금 확인 실패"
lock="$(printf '%s' "$lock" | tr -d '"\\')"
now="$(date -Iseconds)"

case "$action" in
  auto)       what="#자동(자동으로 켜고 이어 달리기 바로 시작)" ;;
  manual)     what="#수동(수동으로 끄고 지금 도는 자동 보여 주기, 그 자동은 단계 끝에서 비켜 줌)" ;;
  manual-now) what="#수동지금(수동으로 끄고 도는 자동 세션을 바로 멈춤)" ;;
esac
msg="사용자가 ${what} 을 입력했다(${now}). .claude/skills/next/auto-toggle.md 의 '3. 키워드' 를 읽고 이 키워드 절차를 먼저 한 뒤 나머지 요청을 처리한다. 지금 잠금: ${lock}"
printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"[auto-toggle] %s"}}\n' "$msg"
exit 0
