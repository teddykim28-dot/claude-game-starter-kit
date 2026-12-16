#!/usr/bin/env bash
# PreToolUse hook: 자동 수락을 켠 세션이면 Notion 조회·수정·생성 도구를 확인 없이 허용한다.
# - 켜기/끄기는 notion-auto-toggle.sh(사용자 입력 #노션자동 / #노션확인)가 한다.
# - 허용 대상: notion-fetch, notion-search, notion-query-data-sources,
#   notion-update-page, notion-create-pages (삭제·이동 등 그 밖의 도구는 대상 아님).
# - `.claude/notion-auto.all`이 있으면 모든 세션에서 켜짐(Git에 포함). 세션별 끄기(notion-auto.off)가 우선.
# - 켜진 세션이 아니면 아무것도 출력하지 않는다(평소처럼 확인 창).
# PC(Git Bash)와 클라우드(bash) 공용. jq 없이 동작한다.
raw="$(cat)"

tool="$(printf '%s' "$raw" | sed -n 's/.*"tool_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
printf '%s' "$tool" | grep -Eq '^mcp__[A-Za-z0-9_-]+__notion-(fetch|search|query-data-sources|update-page|create-pages)$' || exit 0

sid="$(printf '%s' "$raw" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
[ -n "$sid" ] || exit 0

dir="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}/.claude"
list="$dir/notion-auto.sessions"   # #노션자동 으로 켠 세션 (Git 제외)
off="$dir/notion-auto.off"         # #노션확인 으로 끈 세션 (Git 제외, 전체 켜짐보다 우선)
all="$dir/notion-auto.all"         # 이 파일이 있으면 모든 세션에서 켜짐 (Git에 포함, 사용자 지시 2026-11-13)

if [ -f "$off" ] && grep -qxF "$sid" "$off"; then exit 0; fi
if [ -f "$all" ]; then
  reason="notion-auto: 모든 세션 자동 수락(.claude/notion-auto.all, #노션확인 으로 이 세션만 끔)"
elif [ -f "$list" ] && grep -qxF "$sid" "$list"; then
  reason="notion-auto: 이 세션에서 사용자가 #노션자동 으로 켬"
else
  exit 0
fi

printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"allow","permissionDecisionReason":"%s"}}\n' "$reason"
exit 0
