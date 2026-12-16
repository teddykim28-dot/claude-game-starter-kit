#!/usr/bin/env bash
# 전체 테스트 실행 — 클라우드 세션(Ubuntu)과 PC(Git Bash) 공용.
# 새로 clone한 저장소에는 .godot/ 캐시가 없어 class_name 전역 클래스를 찾지 못하므로
# 매번 --import로 캐시를 만든 뒤 tests/run_tests.gd를 실행한다. 실패가 있으면 종료 코드 1.
# 인자는 러너에 넘긴다: bash tools/test.sh --only=btl,evt  /  bash tools/test.sh --verbose
set -u -o pipefail
cd "$(dirname "$0")/.."

WINGET_GODOT="${LOCALAPPDATA:-}/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
if [ -n "${GODOT:-}" ]; then
  :
elif command -v godot >/dev/null 2>&1; then
  GODOT="godot"
elif command -v godot_console >/dev/null 2>&1; then
  GODOT="godot_console"
elif [ -f "$WINGET_GODOT" ]; then
  GODOT="$WINGET_GODOT"
else
  echo "Godot을 찾지 못함 — 클라우드면 환경 설정 스크립트(tools/cloud/setup.sh)를 확인" >&2
  exit 2
fi

"$GODOT" --headless --path . --import >/dev/null 2>&1 || { echo "Godot --import 실패" >&2; exit 2; }
# 기본 출력에서는 엔진 WARNING 묶음(경고 줄 + 들여쓴 at:/backtrace 줄)을 뺀다. 오류 경로 테스트가 일부러 내는
# 경고라 판정과 무관하다(러너는 경고를 실패로 보지 않는다). ERROR와 그 밖의 출력은 그대로 둔다. --verbose면 다 보인다.
case " $* " in
  *" --verbose "*)
    "$GODOT" --headless --path . --script res://tests/run_tests.gd -- "$@" ;;
  *)
    "$GODOT" --headless --path . --script res://tests/run_tests.gd -- "$@" \
      2> >(awk '/^WARNING:/{skip=1; next} skip && /^[ \t]/{next} {skip=0; print}' >&2) ;;
esac
code=$?

# 수치표 점검: 도감 수치표 도구의 표 정의가 data/*.gd와 맞는지 본다(상수 이름을 바꾸고 표 정의를 안 고치면 여기서 걸린다).
# 통과면 조용하고, 어긋나면 이유를 찍고 실패로 만든다. python이 없으면 건너뛴다(Windows의 python3 껍데기는 실행해 보고 거른다).
PY=""
for c in python3 python; do
  if "$c" -c "" >/dev/null 2>&1; then PY="$c"; break; fi
done
if [ -n "$PY" ]; then
  if ! bal="$(PYTHONUTF8=1 "$PY" tools/balance/balance.py check 2>&1)"; then
    echo "FAIL 수치표 점검(tools/balance/balance.py check) — 표 정의 build_tables()를 data/*.gd에 맞춘다"
    echo "$bal" | tail -5 | sed 's/^/    - /'
    [ $code -eq 0 ] && code=1
  fi
else
  echo "수치표 점검 건너뜀(python 없음)" >&2
fi
exit $code
