#!/usr/bin/env bash
# /next 잠금과 태그 대기열 — PC(Git Bash)와 클라우드 세션(Ubuntu) 공용.
#
# 상태는 원격 브랜치 `next-lock`의 커밋에 둔다(파일 `lock`, `pending-tags`, `spec-claims`).
# 갱신은 항상 "현재 끝 커밋 위에 새 커밋 → 강제 없이 push"이므로, 그사이 다른 쪽이
# 먼저 갱신했으면 push가 non-fast-forward로 거절된다(비교 후 교체). 클라우드 프록시는
# 브랜치 삭제와 태그 push를 막으므로 잠금 해제도 삭제가 아니라 빈 `lock` 커밋으로 한다.
# 원격 `origin`이 없으면 같은 규칙을 로컬 브랜치 `next-lock`에 적용한다.
#
# 사용법                                   출력 (종료 코드)
#   status                                 FREE | HELD <요약>, 대기 태그 목록 (0)
#   acquire <mode> <id> <step>             ACQUIRED <token> (0) | BUSY <요약> age=<분>m token=<t> (3)
#                                          | STALE <요약> age=<분>m reason=<age|reboot> token=<t> (5)
#   takeover <old-token> <mode> <id> <step>  TAKEOVER <token> (0) | BUSY <요약> (3)
#   refresh <token> <id> <step>            OK (0) | LOST <요약> (4)
#   release <token>                        OK (0) | LOST <요약> (4)
#   tag-later <tag> <commit>               QUEUED (0)  — 클라우드에서 만든 검증 태그를 PC로 넘김
#   flush-tags                             대기 태그를 만들고 push (PC 전용)
#   drop-tag <tag> <commit>                DROPPED <tag> <commit> | NONE (0) — 잘못 넣은 대기 항목 하나 지움
#
# 공용 멈춤 표시 (파일 `stop` — `.claude/next.stop`과 같은 이유를 기기 사이에 나눈다. 클라우드 VM은
#   실행마다 새로 만들어져 로컬 `next.stop`이 남지 않으므로, 멈춘 원인을 매시간 다시 조사하지 않게 한다)
#   stop-set <이유 한 줄>                   SET (0) — `<host> <KST 시각> <이유>` 한 줄로 덮어씀
#   stop-clear                             CLEARED | NONE (0)
#   status 출력 끝에 `STOP <줄>`이 붙는다.
#
# 명세 점유 (`/next spec` — Git을 바꾸지 않는 명세 단계만, ID마다 따로 잡는다)
#   claim <ID>                             CLAIMED <token> (0) | BUSY <요약> (3) | STALE <요약> reason=<age|reboot> token=<old> (5)
#   claim-takeover <old-token> <ID>        TAKEOVER <token> (0) | BUSY <요약> (3)
#   claim-refresh <token> <ID>             OK (0) | LOST <요약> (4)
#   unclaim <token> <ID>                   OK (0) | LOST <요약> (4)
#   claims                                 점유 목록 한 줄씩 `<ID> <token> <host> <updated> <epoch>` (0)
# 같은 ID를 메인 잠금(`acquire`)이 id로 잡고 있으면 claim은 BUSY다. 메인 잠금은 점유를 보지
# 않으므로, 일반 `/next`가 점유된 ID를 건너뛰는 것은 스킬 규칙으로 지킨다.
# 오류(원격 접근 실패 등)는 종료 코드 2.
#
# 끊긴 실행 판정 (STALE)
#   - 기본: 마지막 갱신 뒤 STALE_MIN(90)분.
#   - 다른 기기(클라우드·다른 PC)가 PC의 메인 잠금을 볼 때: STALE_PC_MIN(180)분. 그 PC 디스크에만 있는
#     (push 안 한) 작업을 다른 기기는 볼 수 없으므로 PC가 돌아올 시간을 더 준다(PC가 두 대일 때 서로에게도
#     같다, 2026-11-30). 명세 점유는 Git 작업이 없어 90분 그대로.
#   - 같은 PC가 쓴 잠금·점유인데 이 PC가 그 뒤에 켜졌으면(재부팅·전원 차단) 시간과 관계없이 바로
#     `reason=reboot`. 켜진 시각은 /proc/uptime(Git Bash·Linux)으로 구한다. Windows '빠른 시작'으로
#     끈 뒤 켠 경우는 가동 시간이 이어져 잡히지 않는다 — 스킬이 세션 상태로 따로 본다.
#   - BUSY·STALE 줄 끝의 token은 스킬이 `takeover`에 넘길 때 쓴다(BUSY여도 같은 PC의 세션이 끝난 것이
#     확인되면 넘겨받는다, 스킬 0단계 2).
set -u -o pipefail

BRANCH="next-lock"
REMOTE="origin"
STALE_MIN="${NEXT_LOCK_STALE_MIN:-90}"
STALE_PC_MIN="${NEXT_LOCK_STALE_PC_MIN:-180}"
LOCAL_REF="refs/heads/$BRANCH"
TRACK_REF="refs/remotes/$REMOTE/$BRANCH"
ZERO="0000000000000000000000000000000000000000"

die() { echo "ERROR $*" >&2; exit 2; }

cd "$(git rev-parse --show-toplevel 2>/dev/null)" || die "Git 저장소가 아님"

if ! git config user.name >/dev/null; then
  export GIT_AUTHOR_NAME="next-lock" GIT_COMMITTER_NAME="next-lock"
fi
if ! git config user.email >/dev/null; then
  export GIT_AUTHOR_EMAIL="next-lock@localhost" GIT_COMMITTER_EMAIL="next-lock@localhost"
fi

has_remote() { git remote get-url "$REMOTE" >/dev/null 2>&1; }
is_cloud() { [ "${CLAUDE_CODE_REMOTE:-}" = "true" ]; }

my_host() {
  if is_cloud; then
    echo "cloud:${CLAUDE_CODE_REMOTE_SESSION_ID:-unknown}"
  else
    echo "pc:$(hostname 2>/dev/null || echo unknown)"
  fi
}

# 현재 끝 커밋(없으면 빈 문자열)을 TIP에 둔다.
load_tip() {
  TIP=""
  if has_remote; then
    local line
    line="$(git ls-remote "$REMOTE" "refs/heads/$BRANCH")" || die "원격 '$REMOTE'에 접근하지 못함"
    if [ -n "$line" ]; then
      git fetch -q "$REMOTE" "+refs/heads/$BRANCH:$TRACK_REF" || die "'$BRANCH' 가져오기 실패"
      TIP="$(git rev-parse -q --verify "$TRACK_REF")"
    fi
  else
    TIP="$(git rev-parse -q --verify "$LOCAL_REF" || true)"
  fi
  LOCK=""
  TAGS=""
  CLAIMS=""
  STOP=""
  if [ -n "$TIP" ]; then
    LOCK="$(git show "$TIP:lock" 2>/dev/null || true)"
    TAGS="$(git show "$TIP:pending-tags" 2>/dev/null || true)"
    CLAIMS="$(git show "$TIP:spec-claims" 2>/dev/null || true)"
    STOP="$(git show "$TIP:stop" 2>/dev/null || true)"
  fi
  NEW_CLAIMS="$CLAIMS"
  NEW_STOP="$STOP"
}

get() { printf '%s\n' "$LOCK" | sed -n "s/^$1=//p" | head -n 1; }

summary() {
  if [ -z "$(get token)" ]; then echo "FREE"; return; fi
  echo "$(get host) $(get mode) $(get id) $(get step) updated=$(get updated)"
}

# 새 상태(NEW_LOCK, NEW_TAGS, NEW_CLAIMS)를 TIP 위에 커밋해 올린다. 경합으로 거절되면 1.
# NEW_CLAIMS·NEW_STOP은 load_tip이 현재 값으로 채우므로 그것을 바꾸지 않는 명령은 손대지 않는다.
publish() {
  local msg="$1" b1 b2 b3 b4 tree commit
  b1="$(printf '%s' "$NEW_LOCK" | git hash-object -w --stdin)" || die "hash-object 실패"
  b2="$(printf '%s' "$NEW_TAGS" | git hash-object -w --stdin)" || die "hash-object 실패"
  b3="$(printf '%s' "$NEW_CLAIMS" | git hash-object -w --stdin)" || die "hash-object 실패"
  b4="$(printf '%s' "$NEW_STOP" | git hash-object -w --stdin)" || die "hash-object 실패"
  tree="$(printf '100644 blob %s\tlock\n100644 blob %s\tpending-tags\n100644 blob %s\tspec-claims\n100644 blob %s\tstop\n' "$b1" "$b2" "$b3" "$b4" | git mktree)" || die "mktree 실패"
  if [ -n "$TIP" ]; then
    commit="$(git commit-tree "$tree" -p "$TIP" -m "$msg")" || die "commit-tree 실패"
  else
    commit="$(git commit-tree "$tree" -m "$msg")" || die "commit-tree 실패"
  fi
  if has_remote; then
    git push -q "$REMOTE" "$commit:refs/heads/$BRANCH" 2>/dev/null || return 1
    git update-ref "$TRACK_REF" "$commit"
  else
    git update-ref "$LOCAL_REF" "$commit" "${TIP:-$ZERO}" 2>/dev/null || return 1
  fi
  return 0
}

now_iso() { date -u +%Y-%m-%dT%H:%M:%SZ; }

lock_body() { # token mode id step
  printf 'token=%s\nhost=%s\nmode=%s\nid=%s\nstep=%s\nupdated=%s\nepoch=%s\n' \
    "$1" "$(my_host)" "$2" "$3" "$4" "$(now_iso)" "$(date -u +%s)"
}

new_token() { head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' | head -c 8; }

# 명세 점유: 줄 형식 `<ID> <token> <host> <updated> <epoch>`
claim_line() { printf '%s\n' "$CLAIMS" | awk -v id="$1" 'NF && $1 == id' | head -n 1; }
claim_field() { printf '%s\n' "$1" | awk -v n="$2" '{ print $n }'; }
claims_without() { printf '%s\n' "$CLAIMS" | awk -v id="$1" 'NF && $1 != id'; }
claim_body() { # id token
  printf '%s %s %s %s %s' "$1" "$2" "$(my_host)" "$(now_iso)" "$(date -u +%s)"
}
claims_with() { # id token — 그 ID 줄을 새 줄로 바꾼 전체 목록
  local rest
  rest="$(claims_without "$1")"
  if [ -n "$rest" ]; then printf '%s\n%s' "$rest" "$(claim_body "$1" "$2")"; else claim_body "$1" "$2"; fi
}
valid_id() { printf '%s' "$1" | grep -Eq '^[A-Z][A-Z0-9]*-[0-9]+$' || die "ID 형식이 아님: $1"; }
# 이 기기가 마지막으로 켜진 시각(epoch). 모르면 빈 값. NEXT_LOCK_BOOT_EPOCH는 시험용.
boot_epoch() {
  if [ -n "${NEXT_LOCK_BOOT_EPOCH:-}" ]; then echo "$NEXT_LOCK_BOOT_EPOCH"; return 0; fi
  local up
  up="$(cut -d. -f1 /proc/uptime 2>/dev/null || true)"
  case "$up" in ''|*[!0-9]*) return 0 ;; esac
  echo $(( $(date -u +%s) - up ))
}
# 잠금·점유를 쓴 기기와 시각으로 판정한다: `alive` | `stale age` | `stale reboot`
# judge <host> <epoch> <lock|claim>
judge() {
  local host="$1" epoch="${2:-0}" kind="$3" limit="$STALE_MIN" boot
  case "$epoch" in ''|*[!0-9]*) epoch=0 ;; esac
  if ! is_cloud && [ "$host" = "$(my_host)" ]; then
    boot="$(boot_epoch)"
    if [ -n "$boot" ] && [ "$boot" -gt $(( epoch + 5 )) ]; then echo "stale reboot"; return 0; fi
  fi
  if [ "$kind" = "lock" ] && [ "${host#pc:}" != "$host" ] && [ "$host" != "$(my_host)" ]; then limit="$STALE_PC_MIN"; fi
  if [ $(( $(date -u +%s) - epoch )) -lt $(( limit * 60 )) ]; then echo "alive"; else echo "stale age"; fi
}
age_min() { local e="${1:-0}"; case "$e" in ''|*[!0-9]*) e=0 ;; esac; echo $(( ($(date -u +%s) - e) / 60 )); }
lock_age_ok() { # 메인 잠금이 살아 있으면 0
  [ "$(judge "$(get host)" "$(get epoch)" lock)" = "alive" ]
}

cmd="${1:-status}"
shift || true

case "$cmd" in
  status)
    load_tip
    if [ -z "$(get token)" ]; then echo "FREE"; else echo "HELD $(summary)"; fi
    if [ -n "$TAGS" ]; then echo "PENDING-TAGS"; printf '%s\n' "$TAGS"; fi
    if [ -n "$CLAIMS" ]; then echo "SPEC-CLAIMS"; printf '%s\n' "$CLAIMS"; fi
    if [ -n "$STOP" ]; then echo "STOP $STOP"; fi
    ;;

  stop-set)
    [ $# -ge 1 ] || die "stop-set <이유 한 줄>"
    reason="$(printf '%s' "$*" | tr '\r\n' '  ')"
    for _ in 1 2 3; do
      load_tip
      NEW_LOCK="$LOCK"; NEW_TAGS="$TAGS"
      NEW_STOP="$(my_host) $(TZ=KST-9 date +%Y-%m-%dT%H:%M)KST $reason"
      if publish "stop-set: $(my_host)"; then echo "SET"; exit 0; fi
    done
    die "멈춤 표시 갱신이 세 번 경합으로 거절됨"
    ;;

  stop-clear)
    for _ in 1 2 3; do
      load_tip
      [ -z "$STOP" ] && { echo "NONE"; exit 0; }
      NEW_LOCK="$LOCK"; NEW_TAGS="$TAGS"; NEW_STOP=""
      if publish "stop-clear: $(my_host)"; then echo "CLEARED"; exit 0; fi
    done
    die "멈춤 표시 갱신이 세 번 경합으로 거절됨"
    ;;

  acquire)
    [ $# -eq 3 ] || die "acquire <mode> <id> <step>"
    load_tip
    if [ -n "$(get token)" ]; then
      verdict="$(judge "$(get host)" "$(get epoch)" lock)"
      age="age=$(age_min "$(get epoch)")m"
      if [ "$verdict" = "alive" ]; then echo "BUSY $(summary) $age token=$(get token)"; exit 3; fi
      echo "STALE $(summary) $age reason=${verdict#stale } token=$(get token)"; exit 5
    fi
    token="$(new_token)"
    NEW_LOCK="$(lock_body "$token" "$1" "$2" "$3")"; NEW_TAGS="$TAGS"
    publish "lock: $(my_host) $1 $2 $3" || { load_tip; echo "BUSY $(summary)"; exit 3; }
    echo "ACQUIRED $token"
    ;;

  takeover)
    [ $# -eq 4 ] || die "takeover <old-token> <mode> <id> <step>"
    load_tip
    if [ "$(get token)" != "$1" ]; then echo "BUSY $(summary)"; exit 3; fi
    token="$(new_token)"
    NEW_LOCK="$(lock_body "$token" "$2" "$3" "$4")"; NEW_TAGS="$TAGS"
    publish "lock(takeover $1): $(my_host) $2 $3 $4" || { load_tip; echo "BUSY $(summary)"; exit 3; }
    echo "TAKEOVER $token"
    ;;

  refresh)
    [ $# -eq 3 ] || die "refresh <token> <id> <step>"
    for _ in 1 2 3; do
      load_tip
      if [ "$(get token)" != "$1" ]; then echo "LOST $(summary)"; exit 4; fi
      NEW_LOCK="$(lock_body "$1" "$(get mode)" "$2" "$3")"; NEW_TAGS="$TAGS"
      if publish "lock: $(my_host) $2 $3"; then echo "OK"; exit 0; fi
    done
    load_tip; echo "LOST $(summary)"; exit 4
    ;;

  release)
    [ $# -eq 1 ] || die "release <token>"
    for _ in 1 2 3; do
      load_tip
      if [ "$(get token)" != "$1" ]; then echo "LOST $(summary)"; exit 4; fi
      NEW_LOCK=""; NEW_TAGS="$TAGS"
      if publish "unlock: $(my_host)"; then echo "OK"; exit 0; fi
    done
    load_tip; echo "LOST $(summary)"; exit 4
    ;;

  tag-later)
    [ $# -eq 2 ] || die "tag-later <tag> <commit>"
    for _ in 1 2 3; do
      load_tip
      if printf '%s\n' "$TAGS" | grep -qx "$1 $2"; then echo "QUEUED"; exit 0; fi
      NEW_LOCK="$LOCK"
      if [ -n "$TAGS" ]; then NEW_TAGS="$(printf '%s\n%s' "$TAGS" "$1 $2")"; else NEW_TAGS="$1 $2"; fi
      if publish "tag-later: $1 $2"; then echo "QUEUED"; exit 0; fi
    done
    die "태그 대기열 갱신이 세 번 경합으로 거절됨"
    ;;

  drop-tag)
    # 잘못 넣은 대기 태그 항목 하나를 지운다(태그 자체는 만들거나 지우지 않음).
    [ $# -eq 2 ] || die "drop-tag <tag> <commit>"
    for _ in 1 2 3; do
      load_tip
      if ! printf '%s\n' "$TAGS" | grep -qxF "$1 $2"; then echo "NONE"; exit 0; fi
      NEW_LOCK="$LOCK"
      NEW_TAGS="$(printf '%s\n' "$TAGS" | grep -vxF "$1 $2" | sed '/^$/d' || true)"
      if publish "drop-tag: $1 $2"; then echo "DROPPED $1 $2"; exit 0; fi
    done
    die "태그 대기열 갱신이 세 번 경합으로 거절됨"
    ;;

  flush-tags)
    is_cloud && die "클라우드 세션은 태그를 push할 수 없음 — PC에서 실행"
    load_tip
    [ -z "$TAGS" ] && { echo "NONE"; exit 0; }
    has_remote && { git fetch -q "$REMOTE" --tags || die "원격 가져오기 실패"; }
    left=""
    while IFS=' ' read -r tag commit; do
      [ -z "$tag" ] && continue
      if ! git rev-parse -q --verify "$commit^{commit}" >/dev/null; then
        echo "SKIP $tag (커밋 $commit 없음)"; left="${left:+$left
}$tag $commit"; continue
      fi
      if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
        [ "$(git rev-parse "$tag^{commit}")" = "$(git rev-parse "$commit^{commit}")" ] \
          || { echo "CONFLICT $tag (다른 커밋에 이미 있음)"; left="${left:+$left
}$tag $commit"; continue; }
      else
        git tag "$tag" "$commit" || { left="${left:+$left
}$tag $commit"; continue; }
      fi
      if has_remote && ! git push -q "$REMOTE" "refs/tags/$tag"; then
        echo "FAILED $tag (push 실패)"; left="${left:+$left
}$tag $commit"; continue
      fi
      echo "TAGGED $tag $commit"
    done <<< "$TAGS"
    for _ in 1 2 3; do
      NEW_LOCK="$LOCK"; NEW_TAGS="$left"
      if publish "flush-tags"; then exit 0; fi
      load_tip
    done
    die "대기열 비우기가 세 번 경합으로 거절됨(태그는 이미 만들어짐, 다시 실행하면 정리됨)"
    ;;

  claims)
    load_tip
    [ -n "$CLAIMS" ] && printf '%s\n' "$CLAIMS"
    exit 0
    ;;

  claim)
    [ $# -eq 1 ] || die "claim <ID>"
    valid_id "$1"
    for _ in 1 2 3; do
      load_tip
      if [ -n "$(get token)" ] && [ "$(get id)" = "$1" ] && lock_age_ok; then
        echo "BUSY lock $(summary)"; exit 3
      fi
      line="$(claim_line "$1")"
      if [ -n "$line" ]; then
        verdict="$(judge "$(claim_field "$line" 3)" "$(claim_field "$line" 5)" claim)"
        if [ "$verdict" = "alive" ]; then echo "BUSY claim $line"; exit 3; fi
        echo "STALE claim $line reason=${verdict#stale } token=$(claim_field "$line" 2)"; exit 5
      fi
      token="$(new_token)"
      NEW_LOCK="$LOCK"; NEW_TAGS="$TAGS"; NEW_CLAIMS="$(claims_with "$1" "$token")"
      if publish "claim: $(my_host) $1"; then echo "CLAIMED $token"; exit 0; fi
    done
    load_tip; echo "BUSY $(claim_line "$1")"; exit 3
    ;;

  claim-takeover)
    [ $# -eq 2 ] || die "claim-takeover <old-token> <ID>"
    valid_id "$2"
    for _ in 1 2 3; do
      load_tip
      line="$(claim_line "$2")"
      if [ "$(claim_field "$line" 2)" != "$1" ]; then echo "BUSY claim $line"; exit 3; fi
      token="$(new_token)"
      NEW_LOCK="$LOCK"; NEW_TAGS="$TAGS"; NEW_CLAIMS="$(claims_with "$2" "$token")"
      if publish "claim(takeover $1): $(my_host) $2"; then echo "TAKEOVER $token"; exit 0; fi
    done
    load_tip; echo "BUSY claim $(claim_line "$2")"; exit 3
    ;;

  claim-refresh)
    [ $# -eq 2 ] || die "claim-refresh <token> <ID>"
    valid_id "$2"
    for _ in 1 2 3; do
      load_tip
      line="$(claim_line "$2")"
      if [ "$(claim_field "$line" 2)" != "$1" ]; then echo "LOST claim $line"; exit 4; fi
      NEW_LOCK="$LOCK"; NEW_TAGS="$TAGS"; NEW_CLAIMS="$(claims_with "$2" "$1")"
      if publish "claim: $(my_host) $2 refresh"; then echo "OK"; exit 0; fi
    done
    load_tip; echo "LOST claim $(claim_line "$2")"; exit 4
    ;;

  unclaim)
    [ $# -eq 2 ] || die "unclaim <token> <ID>"
    valid_id "$2"
    for _ in 1 2 3; do
      load_tip
      line="$(claim_line "$2")"
      if [ "$(claim_field "$line" 2)" != "$1" ]; then echo "LOST claim $line"; exit 4; fi
      NEW_LOCK="$LOCK"; NEW_TAGS="$TAGS"; NEW_CLAIMS="$(claims_without "$2")"
      if publish "unclaim: $(my_host) $2"; then echo "OK"; exit 0; fi
    done
    load_tip; echo "LOST claim $(claim_line "$2")"; exit 4
    ;;

  *)
    die "알 수 없는 명령: $cmd"
    ;;
esac
