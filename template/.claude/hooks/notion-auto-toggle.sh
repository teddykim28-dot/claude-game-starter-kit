#!/usr/bin/env bash
# UserPromptSubmit hook: 세션별 Notion 자동 수락 켜기/끄기.
# 사용자가 프롬프트에 아래 키워드를 쓰면 이 세션의 session_id를 목록 파일에 넣거나 뺀다.
#   켜기: #노션자동  또는 #notion-auto
#   끄기: #노션확인  또는 #notion-ask
# 목록 파일 .claude/notion-auto.sessions(켬)·notion-auto.off(끔)는 Git에서 제외된다(기기·VM 안에서만 유효).
# .claude/notion-auto.all(Git에 포함)이 있으면 모든 세션이 기본으로 켜지고, 끔 목록이 그보다 우선한다.
# 허용 판단은 notion-auto-allow.sh(PreToolUse)가 한다. 이 스크립트는 Claude가 아니라
# 사용자가 입력한 문장으로만 실행되므로, 켜고 끄는 결정은 사용자에게 남는다.
# PC(Git Bash)와 클라우드(bash) 공용. jq 없이 동작한다.
raw="$(cat)"

# 예약 작업(/next auto)이 보낸 프롬프트는 무시한다.
if printf '%s' "$raw" | grep -q '\[SCHEDULED TASK'; then
  exit 0
fi

action=""
if printf '%s' "$raw" | grep -Eq '#(노션자동|notion-auto)([^[:alnum:]_-]|$)'; then
  action="on"
fi
if printf '%s' "$raw" | grep -Eq '#(노션확인|notion-ask)([^[:alnum:]_-]|$)'; then
  action="off"
fi
[ -n "$action" ] || exit 0

sid="$(printf '%s' "$raw" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
[ -n "$sid" ] || exit 0

dir="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}/.claude"
list="$dir/notion-auto.sessions"
off="$dir/notion-auto.off"
touch "$list" "$off" 2>/dev/null || exit 0
# 켜기: 켠 목록에 넣고 끈 목록에서 뺀다. 끄기: 반대. 끈 목록은 전체 켜짐(notion-auto.all)보다 우선한다.
if [ "$action" = "on" ]; then add="$list"; del="$off"; else add="$off"; del="$list"; fi
tmp="$del.tmp.$$"
grep -vxF "$sid" "$del" > "$tmp" 2>/dev/null || true
mv -f "$tmp" "$del"
tmp="$add.tmp.$$"
grep -vxF "$sid" "$add" > "$tmp" 2>/dev/null || true
printf '%s\n' "$sid" >> "$tmp"
mv -f "$tmp" "$add"
if [ "$action" = "on" ]; then
  msg="이 세션에서 Notion 조회·수정·생성 도구를 확인 없이 허용합니다(#노션확인 으로 끔)."
else
  msg="이 세션의 Notion 자동 수락을 껐습니다. 다시 확인 창이 뜹니다(전체 켜짐이어도 이 세션은 꺼짐, #노션자동 으로 다시 켬)."
fi
printf '{"hookSpecificOutput":{"hookEventName":"UserPromptSubmit","additionalContext":"[notion-auto] %s"}}\n' "$msg"
exit 0
