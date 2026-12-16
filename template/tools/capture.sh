#!/usr/bin/env bash
# 화면 캡처 — 클라우드 세션(Ubuntu)과 PC(Git Bash) 공용. 씬을 실제로 그려 PNG로 남긴다(판정 없는 검토용).
# 사용법: bash tools/capture.sh <res://씬.tscn> [옵션...]
#   --size=405x720,360x800   여러 크기를 쉼표로 주면 크기마다 한 번씩 실행한다(기본 405x720).
#   그 밖의 옵션(--at, --tap, --save-from, --out)은 tools/capture/capture.gd 머리말 참고.
# 예: bash tools/capture.sh res://view/intro_view.tscn --size=405x720,360x800 --at=1,3 --tap=360,640@1.5
# 클라우드(DISPLAY 없음, xvfb-run 있음)는 Xvfb 가상 화면에서 opengl3로 그린다. --headless는 그림을 그리지 않아 쓰지 않는다.
# PC는 프로젝트 기본 드라이버로 그린다(노트북 Intel Arc에서 opengl3가 몇 프레임 뒤 멈춤, 2026-12-08). CAPTURE_DRIVER=<이름>으로 바꿀 수 있다.
# 크기마다 CAPTURE_TIMEOUT초(기본 90)가 지나면 끊고 실패로 본다(멈춘 창이 남지 않게).
# 출력: 쓴 PNG 경로를 한 줄씩. 실패하면 종료 코드 1(인자 오류 2).
set -u -o pipefail
cd "$(dirname "$0")/.."

if [ $# -lt 1 ]; then
  sed -n '2,7p' "$0" >&2
  exit 2
fi
SCENE="$1"; shift

WINGET_GODOT="${LOCALAPPDATA:-}/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
if [ -n "${GODOT:-}" ]; then :
elif command -v godot >/dev/null 2>&1; then GODOT="godot"
elif command -v godot_console >/dev/null 2>&1; then GODOT="godot_console"
elif [ -f "$WINGET_GODOT" ]; then GODOT="$WINGET_GODOT"
else echo "Godot을 찾지 못함" >&2; exit 2; fi

SIZES="405x720"
REST=()
for a in "$@"; do
  case "$a" in
    --size=*) SIZES="${a#--size=}" ;;
    *) REST+=("$a") ;;
  esac
done

[ -d .godot ] || "$GODOT" --headless --path . --import >/dev/null 2>&1

WRAP=()
DRIVER="${CAPTURE_DRIVER:-}"
if [ -z "${DISPLAY:-}" ] && command -v xvfb-run >/dev/null 2>&1; then
  WRAP=(xvfb-run -a -s "-screen 0 2000x2000x24")
  DRIVER="${DRIVER:-opengl3}"
fi
DRIVER_ARGS=()
[ -n "$DRIVER" ] && DRIVER_ARGS=(--rendering-driver "$DRIVER")
TIMEOUT_CMD=()
command -v timeout >/dev/null 2>&1 && TIMEOUT_CMD=(timeout "${CAPTURE_TIMEOUT:-90}")

status=0
IFS=',' read -ra SIZE_LIST <<< "$SIZES"
for size in "${SIZE_LIST[@]}"; do
  # 엔진 시작 줄·WARNING 묶음은 빼고 캡처 경로와 오류만 보인다.
  out="$("${TIMEOUT_CMD[@]}" "${WRAP[@]}" "$GODOT" --path . "${DRIVER_ARGS[@]}" --audio-driver Dummy --script res://tools/capture/capture.gd \
    -- --scene="$SCENE" --size="$size" "${REST[@]}" 2>&1)"
  code=$?
  if [ $code -eq 124 ]; then
    # 끊긴 엔진이 남기는 종료 오류 묶음은 원인과 무관해 보이지 않는다.
    echo "capture: ${CAPTURE_TIMEOUT:-90}초 안에 끝나지 않아 끊음 ($size). 드라이버를 바꾸려면 CAPTURE_DRIVER=<이름>" >&2
  else
    printf '%s\n' "$out" | grep -E '\.png$|^capture:|^(SCRIPT )?ERROR' || true
  fi
  [ $code -eq 0 ] || status=1
done
exit $status
