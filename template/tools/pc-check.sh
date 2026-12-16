#!/usr/bin/env bash
# PC 개발 환경 점검 — 새 PC(보조 PC)를 노트북과 같은 환경으로 맞출 때와, 환경이 의심될 때 쓴다.
# Git Bash(Windows)에서 저장소 안 어디서든 실행한다. 아무것도 설치하거나 고치지 않는다(읽기만).
# 절차와 설치 명령은 docs/pc-setup.md.
#
# 사용법: bash tools/pc-check.sh [--test]     --test는 마지막에 전체 테스트(tools/test.sh)까지 돌린다
# 출력 (한 줄씩, 마지막 줄은 RESULT)
#   OK <항목> <세부> | MISSING <항목> — <할 일> | WARN <항목> — <할 일> | INFO <내용>
#   RESULT OK | RESULT MISSING <n>
# 종료 코드: 0 (필수 항목 모두 있음), 1 (MISSING 있음 또는 --test 실패), 2 (Git 저장소가 아님)
set -u -o pipefail

GODOT_VERSION="4.7.2"
cd "$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "ERROR Git 저장소가 아님" >&2; exit 2; }

missing=0
ok() { echo "OK $*"; }
miss() { echo "MISSING $*"; missing=$((missing + 1)); }
warn() { echo "WARN $*"; }

# --- Git ----------------------------------------------------------------------
ok "git $(git --version | awk '{ print $3 }')"
if [ -n "$(git config user.name)" ] && [ -n "$(git config user.email)" ]; then
  ok "git-identity $(git config user.name)"
else
  miss "git-identity — git config --global user.name \"<이름>\" / user.email \"<메일>\" (없으면 커밋이 안 된다)"
fi
if git ls-remote origin refs/heads/main >/dev/null 2>&1; then
  ok "origin $(git remote get-url origin)"
else
  miss "origin — 원격에 접근하지 못함(GitHub 로그인: git fetch origin 을 한 번 실행해 브라우저 로그인)"
fi

# --- Godot (tools/test.sh와 같은 순서로 찾는다) ----------------------------------
WINGET_GODOT="${LOCALAPPDATA:-}/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v${GODOT_VERSION}-stable_win64_console.exe"
GODOT_BIN="${GODOT:-}"
if [ -z "$GODOT_BIN" ]; then
  if command -v godot >/dev/null 2>&1; then GODOT_BIN="godot"
  elif command -v godot_console >/dev/null 2>&1; then GODOT_BIN="godot_console"
  elif [ -f "$WINGET_GODOT" ]; then GODOT_BIN="$WINGET_GODOT"
  fi
fi
if [ -z "$GODOT_BIN" ]; then
  miss "godot — winget install --id GodotEngine.GodotEngine -e --version ${GODOT_VERSION} (설치 뒤 새 터미널)"
else
  ver="$("$GODOT_BIN" --version 2>/dev/null | head -n 1 | tr -d '\r')"
  case "$ver" in
    "${GODOT_VERSION}.stable"*) ok "godot $ver ($GODOT_BIN)" ;;
    *) miss "godot — 버전이 다름(${ver:-실행 실패}), ${GODOT_VERSION} 표준판이 필요" ;;
  esac
fi

# --- Python (tools/*.py는 python3로 부른다) --------------------------------------
if python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
  ok "python3 $(python3 -c 'import platform; print(platform.python_version())' | tr -d '\r')"
elif python -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
  miss "python3 — python은 있고 python3 이름이 없음. PowerShell에서: Copy-Item (Get-Command python).Source ((Get-Command python).Source -replace 'python\\.exe\$','python3.exe')"
else
  miss "python3 — winget install --id Python.Python.3.12 -e (설치 뒤 새 터미널)"
fi
if command -v gdlint >/dev/null 2>&1; then
  ok "gdlint $(gdlint --version 2>&1 | head -n 1 | tr -d '\r')"
else
  miss "gdlint — pip install \"gdtoolkit==4.*\""
fi

# --- 잠금에 쓰는 기기 이름 (PC끼리 달라야 한다 — 같으면 서로의 잠금을 자기 것으로 본다) ---
me="pc:$(hostname 2>/dev/null || echo unknown)"
echo "INFO 이 PC의 잠금 이름: $me"
if git fetch -q origin "+refs/heads/next-lock:refs/remotes/origin/next-lock" 2>/dev/null; then
  known="$(git log --format=%s refs/remotes/origin/next-lock 2>/dev/null | grep -o 'pc:[^ ]*' | sort -u | tr '\n' ' ')"
  echo "INFO 잠금 기록에 있는 PC 이름: ${known:-없음}"
  case " $known " in
    *" $me "*) warn "hostname — 이 이름으로 잠금을 쓴 기록이 있다. 이 PC에서 처음 쓰는 것이라면 다른 PC와 이름이 같은 것이니 Windows 설정에서 PC 이름을 바꾼다" ;;
  esac
fi

# --- 선택 항목 -----------------------------------------------------------------
TEMPLATE="${APPDATA:-}/Godot/export_templates/${GODOT_VERSION}.stable/windows_release_x86_64.exe"
if [ -f "$TEMPLATE" ]; then ok "export-template ${GODOT_VERSION}.stable"
else echo "INFO 내보내기 템플릿 없음(선택) — exe 빌드는 건너뛰고 현재 코드 실행으로 확인한다"
fi

if [ "$missing" -gt 0 ]; then echo "RESULT MISSING $missing"; exit 1; fi
if [ "${1:-}" = "--test" ]; then
  bash tools/test.sh || { echo "RESULT MISSING 1 (테스트 실패)"; exit 1; }
fi
echo "RESULT OK"
