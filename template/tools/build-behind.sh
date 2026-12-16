#!/usr/bin/env bash
# 최근 테스트 플레이 빌드가 main보다 뒤처졌는지 본다 — /next 5단계 '빌드 맞추기'(build.md)가 쓴다.
#
#   bash tools/build-behind.sh [<기준 ref, 기본 main>]
#
# 출력(한 줄, 종료 코드 0):
#   BEHIND <빌드 커밋|none>..<main 커밋>  최근 빌드 뒤 게임에 들어가는 파일이 바뀜 → 빌드한다
#   UP-TO-DATE <빌드 커밋>                 최근 빌드에 main의 게임 파일이 모두 들어 있음
#   NO-TEMPLATE                            내보내기 템플릿이 없음(빌드하지 않음, play.cmd로 실행)
#   CLOUD                                  클라우드 세션(빌드하지 않음)
# 빌드 폴더 이름은 build/<YYYYMMDD-HHmm>-<짧은 커밋>/__EXE_NAME__.exe (build.md 3).
# 게임에 들어가지 않는 경로(문서·도구·테스트·작업 방식)만 바뀐 것은 뒤처진 것으로 보지 않는다.
set -u
cd "$(dirname "$0")/.." || exit 2

if [ "${CLAUDE_CODE_REMOTE:-}" = "true" ]; then
  echo "CLOUD"; exit 0
fi

ref="${1:-main}"
head=$(git rev-parse --short "$ref" 2>/dev/null) || { echo "ERROR: $ref 없음" >&2; exit 2; }

tpl_dir="${APPDATA:-}"
if [ -n "$tpl_dir" ] && command -v cygpath >/dev/null 2>&1; then
  tpl_dir=$(cygpath -u "$tpl_dir")
fi
tpl="$tpl_dir/Godot/export_templates/4.7.2.stable/windows_release_x86_64.exe"
if [ -z "${APPDATA:-}" ] || [ ! -f "$tpl" ]; then
  echo "NO-TEMPLATE"; exit 0
fi

# 가장 최근 빌드 폴더(이름순 마지막)에서 커밋을 꺼낸다. exe가 없는 폴더(실패한 빌드)는 건너뛴다.
last=""
for d in $(ls -1d build/[0-9]*-[0-9]*-* 2>/dev/null | sort -r); do
  if [ -f "$d/__EXE_NAME__.exe" ]; then last="${d##*-}"; break; fi
done
if [ -z "$last" ] || ! git cat-file -e "${last}^{commit}" 2>/dev/null; then
  echo "BEHIND none..$head"; exit 0
fi

changed=$(git diff --name-only "$last" "$ref" -- . \
  ':(exclude).claude/**' ':(exclude)tools/**' ':(exclude)tests/**' ':(exclude)docs/**' \
  ':(exclude).github/**' ':(exclude)addons/gdUnit4/**' ':(exclude)*.md' ':(exclude)gdlintrc' \
  ':(exclude).gitignore' ':(exclude).gitattributes' ':(exclude)*.cmd' 2>/dev/null)
if [ -n "$changed" ]; then
  echo "BEHIND $last..$head"
else
  echo "UP-TO-DATE $last"
fi
