#!/usr/bin/env bash
# main에 병합되지 않은 작업 브랜치 목록 (2026-12-10 사용자 지시 — 커밋만 하고 병합이 빠진 브랜치가
# 하루 넘게 빌드에서 빠졌던 일을 막는다). 읽기만 한다(fetch도 하지 않는다 — 부르는 쪽이 먼저 fetch).
#
# 사용: bash tools/unmerged.sh [--min-hours=N]
#   작업 브랜치(<id>/…·setup/…·hotfix/…·rework/…, 로컬과 origin 모두) 중 origin/main(없으면 main)에
#   들어가지 않은 커밋이 있는 것을, 마지막 커밋이 N시간(기본 0) 넘게 지난 것만 보인다.
#   claude/…·keep/…·next-lock·main은 보지 않는다.
# 출력: 없으면 `NONE`, 있으면 한 줄씩
#   `UNMERGED <브랜치> <지난 시간>h ahead=<main에 없는 커밋 수> <짧은 해시> <제목>`
set -euo pipefail
cd "$(dirname "$0")/.."

min_hours=0
for arg in "$@"; do
	case "$arg" in
		--min-hours=*) min_hours="${arg#--min-hours=}" ;;
		*) echo "알 수 없는 인자: $arg" >&2; exit 2 ;;
	esac
done

base=origin/main
git rev-parse -q --verify "$base" >/dev/null || base=main
now=$(date +%s)

declare -A seen=()
found=0
while IFS= read -r ref; do
	name="${ref#refs/heads/}"
	name="${name#refs/remotes/origin/}"
	case "$name" in
		main|HEAD|next-lock|claude/*|keep/*) continue ;;
		setup/*|hotfix/*|rework/*|*/*) ;;
		*) continue ;;
	esac
	[ -n "${seen[$name]:-}" ] && continue
	seen[$name]=1
	# 로컬과 원격이 다르면 더 앞선 쪽(main에 없는 커밋이 많은 쪽)을 본다.
	best=""
	best_ahead=-1
	for r in "refs/heads/$name" "refs/remotes/origin/$name"; do
		git rev-parse -q --verify "$r" >/dev/null || continue
		a=$(git rev-list --count "$base..$r")
		if [ "$a" -gt "$best_ahead" ]; then best="$r"; best_ahead="$a"; fi
	done
	[ "$best_ahead" -gt 0 ] || continue
	ts=$(git log -1 --format=%ct "$best")
	hours=$(( (now - ts) / 3600 ))
	[ "$hours" -ge "$min_hours" ] || continue
	echo "UNMERGED $name ${hours}h ahead=$best_ahead $(git log -1 --format='%h %s' "$best")"
	found=1
done < <(git for-each-ref --format='%(refname)' refs/heads refs/remotes/origin)

[ "$found" -eq 1 ] || echo NONE
