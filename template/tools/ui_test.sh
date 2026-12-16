#!/usr/bin/env bash
# [보류] gdUnit4(addons/gdUnit4)와 tests/ui/가 아직 이 저장소에 없어 지금은 돌지 않는다(2026-11-30). 화면 테스트는 기본 러너
# (tests/<id>/test_<id>_ui.gd, tools/test.sh)로 쓴다. gdUnit4를 들이면(사용자 승인 SETUP) 이 줄을 지운다.
# 화면 입력 테스트(gdUnit4, addons/gdUnit4) — 클라우드·PC(Git Bash) 공용. tests/ui/ 아래 GdUnitTestSuite만 실행한다.
# 기본 규칙·코어 테스트는 계속 tools/test.sh(자체 러너)로 돌린다. 이 스크립트는 화면 조작(클릭·터치·신호 대기)이 필요한 AC용.
# 사용법: bash tools/ui_test.sh [res://tests/ui/<파일>.gd]   (인자 없으면 tests/ui 전체)
# 출력: 실패와 요약만. 실패가 있으면 종료 코드 1(Godot 못 찾으면 2). 보고서는 reports/(Git 제외).
set -u -o pipefail
cd "$(dirname "$0")/.."

WINGET_GODOT="${LOCALAPPDATA:-}/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
if [ -n "${GODOT:-}" ]; then :
elif command -v godot >/dev/null 2>&1; then GODOT="$(command -v godot)"
elif command -v godot_console >/dev/null 2>&1; then GODOT="$(command -v godot_console)"
elif [ -f "$WINGET_GODOT" ]; then GODOT="$WINGET_GODOT"
else echo "Godot을 찾지 못함" >&2; exit 2; fi

[ -d .godot ] || "$GODOT" --headless --path . --import >/dev/null 2>&1
TARGET="${1:-res://tests/ui}"
out="$("$GODOT" --headless --path . -s -d --remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
  --ignoreHeadlessMode -a "$TARGET" -c 2>&1)"
code=$?
# 색 코드를 지우고 실패(이유 4줄 포함)와 마지막 요약만 보인다. 원격 디버거 접속 거부 줄은 일부러 낸 것이라 뺀다.
printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*m//g' | grep -v -E 'remote port number|Remote Debugger' \
  | grep -E -A4 ' FAILED |SCRIPT ERROR|Parse Error|^Overall Summary' | grep -v -E '^\s*$|^--$' | tail -40
[ $code -eq 0 ] && exit 0
exit 1
