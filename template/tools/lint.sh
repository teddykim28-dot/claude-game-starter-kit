#!/usr/bin/env bash
# GDScript 문법·이름 검사(gdlint, 설정은 저장소 루트 gdlintrc) — 클라우드·PC(Git Bash) 공용.
# 사용법: bash tools/lint.sh            추적 중인 .gd 전체
#         bash tools/lint.sh <범위>     그 Git 범위(예: main..HEAD, <커밋>^!)에서 바뀐 .gd만(검토용, 토큰 절약)
# addons/(외부 애드온)는 검사하지 않는다.
# 출력: 문제 줄과 요약 한 줄. 문제가 있으면 종료 코드 1, gdlint가 없으면 2.
# 설치: pip install "gdtoolkit==4.*" (클라우드는 tools/cloud/setup.sh가 설치)
set -u -o pipefail
cd "$(dirname "$0")/.."
if ! command -v gdlint >/dev/null 2>&1; then
  echo "gdlint 없음 — pip install \"gdtoolkit==4.*\"" >&2
  exit 2
fi
if [ $# -ge 1 ]; then
  mapfile -t FILES < <(git diff --name-only --diff-filter=d "$1" -- '*.gd' ':!addons/')
else
  mapfile -t FILES < <(git ls-files '*.gd' ':!addons/')
fi
if [ ${#FILES[@]} -eq 0 ]; then
  echo "검사할 .gd 없음"
  exit 0
fi
gdlint "${FILES[@]}" 2>&1
