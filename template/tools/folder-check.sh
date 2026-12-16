#!/usr/bin/env bash
# /next 잠금을 잡은 직후의 작업 폴더 점검 — PC 전원 차단 같은 끊긴 실행이 남긴 것을 정리한다.
# PC(Git Bash)와 클라우드(Ubuntu) 공용이지만 스킬은 PC에서만 부른다(클라우드는 매번 새로 clone).
# **메인 잠금(`tools/next-lock.sh acquire`/`takeover`)을 가진 쪽만 실행한다** — 브랜치를 바꿀 수 있다.
#
# 1. Git 잠금 파일(`.git/index.lock` 등): GITLOCK_MIN(10)분보다 오래됐고 실행 중인 git이 없으면 지운다.
# 2. 현재 브랜치가 작업 브랜치(`<id>/…`·`setup/…`·`hotfix/…`·`rework/…`)일 때, 원격과 비교한다.
#    - 원격만 앞섬, 이 폴더는 깨끗           → 원격으로 앞으로 맞춤(fast-forward)
#    - 이 폴더만 앞섬(원격은 그대로)          → push (못 올린 커밋)
#    - 이미 `main`에 병합됨, 깨끗             → `main`으로 옮기고 로컬 브랜치 `-d`
#    - 다른 기기가 이어 갔는데(원격이 앞섬·이미 병합) 이 폴더에만 있는 작업(미커밋·안 올린 커밋)이 있음
#      → 이 브랜치를 `keep/<브랜치>-<KST 시각>`으로 이름을 바꿔 남은 변경까지 커밋·push하고 `main`으로 간다.
#        아무것도 지우거나 되감지 않는다. 같은 이름의 작업 브랜치는 다음에 원격에서 다시 받는다.
#    - 그 밖(미커밋 변경만 있음 등)         → 그대로 이어 감(스킬 단계 표의 `구현 중` + 미커밋 변경)
#
# 출력 (한 줄씩, 마지막 줄은 RESULT)
#   GITLOCK-REMOVED <파일> <분>m | GITLOCK-LEFT <파일> <분>m <git-running|recent>
#   BRANCH-SKIP <브랜치> | BRANCH-OK <브랜치> dirty=<n> | BRANCH-FF <브랜치> <n> | BRANCH-PUSHED <브랜치> <n>
#   BRANCH-DONE <브랜치>
#   KEPT <보관 브랜치> from=<브랜치> dirty=<n> ahead=<n> behind=<n> merged=<0|1>
#   RESULT OK | RESULT KEPT | RESULT STOP <이유>
# 종료 코드: 0 (OK·KEPT), 6 (STOP — 스킬의 멈춤 조건), 2 (오류)
set -u -o pipefail

REMOTE="origin"
GITLOCK_MIN="${GITLOCK_MIN:-10}"

die() { echo "ERROR $*" >&2; exit 2; }
stop() { echo "RESULT STOP $*"; exit 6; }

cd "$(git rev-parse --show-toplevel 2>/dev/null)" || die "Git 저장소가 아님"
has_remote() { git remote get-url "$REMOTE" >/dev/null 2>&1; }

git_running() { # 이 기기에서 git 프로세스가 돌고 있으면 0
  if command -v tasklist >/dev/null 2>&1; then
    MSYS_NO_PATHCONV=1 tasklist /FI "IMAGENAME eq git.exe" /NH 2>/dev/null | grep -qi '^git\.exe'
  elif command -v pgrep >/dev/null 2>&1; then
    pgrep -x git >/dev/null 2>&1
  else
    return 0 # 알 수 없으면 돈다고 본다(지우지 않음)
  fi
}

# --- 1. Git 잠금 파일 ----------------------------------------------------------
# Git Bash의 rev-parse는 `F:/…` 꼴을 주므로 pwd로 `/f/…` 꼴에 맞춘다(중복 제거·표시용).
gitdir="$(cd "$(git rev-parse --absolute-git-dir)" && pwd)" || die "git 폴더를 찾지 못함"
common="$(cd "$(git rev-parse --git-common-dir)" && pwd)" || die "git 공용 폴더를 찾지 못함"
locks="$( { find "$gitdir" -maxdepth 1 -name '*.lock' -type f 2>/dev/null
            find "$common" -path "$common/objects" -prune -o -path "$common/worktrees" -prune \
                 -o -name '*.lock' -type f -print 2>/dev/null; } | sort -u)"
if [ -n "$locks" ]; then
  running=1; git_running && running=0
  now="$(date +%s)"
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    age=$(( (now - $(stat -c %Y "$f")) / 60 ))
    rel="${f#"$PWD"/}"
    if [ "$running" -eq 0 ]; then echo "GITLOCK-LEFT $rel ${age}m git-running"
    elif [ "$age" -lt "$GITLOCK_MIN" ]; then echo "GITLOCK-LEFT $rel ${age}m recent"
    else rm -f "$f" && echo "GITLOCK-REMOVED $rel ${age}m"
    fi
  done <<< "$locks"
fi
git status --porcelain >/dev/null 2>&1 || stop "git status 실패(Git 잠금 파일이 남았거나 저장소 손상)"

# --- 2. 작업 브랜치 비교 --------------------------------------------------------
B="$(git branch --show-current)"
case "$B" in
  ''|main) echo "RESULT OK"; exit 0 ;;
esac
if ! printf '%s' "$B" | grep -Eq '^([a-z][a-z0-9]*-[0-9]+|setup|hotfix|rework)/'; then
  echo "BRANCH-SKIP $B"; echo "RESULT OK"; exit 0
fi
has_remote || { echo "BRANCH-OK $B dirty=$(git status --porcelain | wc -l | tr -d ' ')"; echo "RESULT OK"; exit 0; }

git fetch -q "$REMOTE" --prune || die "원격 가져오기 실패"
OM="refs/remotes/$REMOTE/main"
OB="refs/remotes/$REMOTE/$B"
git rev-parse -q --verify "$OM" >/dev/null || die "원격 main 없음"

dirty="$(git status --porcelain | wc -l | tr -d ' ')"
if git rev-parse -q --verify "$OB" >/dev/null; then
  ahead="$(git rev-list --count "$OB..$B")"; behind="$(git rev-list --count "$B..$OB")"
else
  ahead="$(git rev-list --count "$OM..$B")"; behind=0
fi
# 병합됨: 만든 뒤 커밋이 있었고(reflog 첫 항목과 다름) 지금 원격 main에 들어 있음.
# 커밋 없이 만든 직후의 브랜치는 main의 조상이라 병합된 것처럼 보이므로 reflog로 가른다.
merged=0
created="$(git reflog show --format=%H "refs/heads/$B" 2>/dev/null | tail -n 1)"
if [ -n "$created" ] && [ "$created" != "$(git rev-parse "$B")" ] \
   && git merge-base --is-ancestor "$B" "$OM"; then
  merged=1
fi

if [ "$behind" -gt 0 ] || [ "$merged" -eq 1 ]; then
  if [ "$dirty" -eq 0 ] && [ "$ahead" -eq 0 ]; then
    if [ "$merged" -eq 1 ] && [ "$behind" -eq 0 ]; then
      git switch -q main || stop "main으로 옮기지 못함"
      git merge -q --ff-only "$OM" || stop "main이 원격과 갈라짐"
      git branch -q -d "$B" || stop "병합된 로컬 브랜치 $B 정리 실패"
      echo "BRANCH-DONE $B"; echo "RESULT OK"; exit 0
    fi
    git merge -q --ff-only "$OB" || stop "$B fast-forward 실패"
    echo "BRANCH-FF $B $behind"; echo "RESULT OK"; exit 0
  fi
  K="keep/${B//\//-}-$(TZ=KST-9 date +%Y%m%d-%H%M)"
  git branch -m "$B" "$K" || stop "보관 브랜치 이름 바꾸기 실패"
  if [ "$dirty" -gt 0 ]; then
    git add -A && git commit -q -m "SETUP: 보관 — $B에 이 폴더만 있던 작업" \
      -m "다른 기기가 이어 간 브랜치(ahead=$ahead behind=$behind merged=$merged, 미커밋 $dirty개). tools/folder-check.sh" \
      || stop "보관 커밋 실패(브랜치 $K)"
  fi
  git push -q -u "$REMOTE" "$K" || stop "보관 브랜치 push 실패($K, 로컬에는 있음)"
  git switch -q main || stop "main으로 옮기지 못함(보관 $K는 push됨)"
  git merge -q --ff-only "$OM" || stop "main이 원격과 갈라짐(보관 $K는 push됨)"
  echo "KEPT $K from=$B dirty=$dirty ahead=$ahead behind=$behind merged=$merged"
  echo "RESULT KEPT"; exit 0
fi

if [ "$ahead" -gt 0 ]; then
  git push -q -u "$REMOTE" "$B" || stop "$B push 실패"
  echo "BRANCH-PUSHED $B $ahead"
fi
echo "BRANCH-OK $B dirty=$dirty"
echo "RESULT OK"
