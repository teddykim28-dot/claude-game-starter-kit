#!/usr/bin/env bash
# 하루치 토큰 사용 보고 — PC(Git Bash)와 클라우드 공용. 하루 일지의 '토큰 절약 검토'가 쓴다(SETUP 2026-11-16).
# 사용법: bash tools/token-report.sh [YYYY-MM-DD] [--top=N]   (날짜를 빼면 어제)
# 세션 기록 폴더: CLAUDE_TRANSCRIPTS가 있으면 그것, 없으면 ~/.claude/projects 아래 이름에 __PROJECT_SLUG__이 든 폴더 전부.
# 엔진 경고는 버리고 보고만 찍는다. 기록이 없으면 '기록 없음' 한 줄. 이 기기의 세션만 보인다(PC 보고에 클라우드 세션은 없다).
set -u -o pipefail
cd "$(dirname "$0")/.."

WINGET_GODOT="${LOCALAPPDATA:-}/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
if [ -n "${GODOT:-}" ]; then :
elif command -v godot >/dev/null 2>&1; then GODOT="godot"
elif command -v godot_console >/dev/null 2>&1; then GODOT="godot_console"
elif [ -f "$WINGET_GODOT" ]; then GODOT="$WINGET_GODOT"
else echo "Godot을 찾지 못함" >&2; exit 2; fi

ARGS=()
for a in "$@"; do
  case "$a" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ARGS+=("--date=$a") ;;
    *) ARGS+=("$a") ;;
  esac
done

if [ -n "${CLAUDE_TRANSCRIPTS:-}" ]; then
  DIRS=("$CLAUDE_TRANSCRIPTS")
else
  mapfile -t DIRS < <(ls -d "$HOME"/.claude/projects/*__PROJECT_SLUG__* 2>/dev/null)
fi
if [ ${#DIRS[@]} -eq 0 ]; then
  echo "토큰 보고: 세션 기록 폴더 없음 ($HOME/.claude/projects)"
  exit 0
fi
for d in "${DIRS[@]}"; do
  command -v cygpath >/dev/null 2>&1 && d="$(cygpath -m "$d")"
  [ ${#DIRS[@]} -gt 1 ] && echo "== $(basename "$d")"
  "$GODOT" --headless --path . --script res://tools/token_report.gd -- --dir="$d" "${ARGS[@]}" 2>/dev/null \
    | grep -v -e '^Godot Engine v' -e '^\[godot_ai' -e '^$'
done
