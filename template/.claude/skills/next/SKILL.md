---
name: next
description: 저장된 상태(Notion 명세 DB, Git, 작업 기록)를 읽어 다음 단계를 찾고 사용자에게 묻지 않고 이어서 진행한다. 새 세션을 시작할 때와 사용 제한으로 멈춘 뒤 재개할 때 쓴다. 한 번 실행하면 시스템 ID 하나의 한 구간(명세 단계는 구현 준비까지, 구현 단계는 검증 완료까지)을 진행하고 멈춘다. `/next spec [ID]`는 명세 단계만(구현 준비까지) ID별 점유로 진행해 여러 세션에서 동시에 쓸 수 있다.
---

# /next — 다음 단계 이어 하기

이 세션은 이전 대화를 기억하지 못한다고 가정한다. 판단 근거는 아래 세 곳뿐이다. 사용자에게 확인을 묻지 않고 진행하되, **멈춤 조건**에 해당하면 그 자리에서 멈추고 보고한다.

**모든 진행 알림과 보고는 한국어로 쓴다.** 입력이 `/next`뿐이라 영어로 답하기 쉬우니 특히 주의한다. 하위 에이전트에게 맡길 때도 "보고는 한국어로"를 함께 전달한다.

## 0. 실행 모드와 빠른 종료 (Notion을 읽기 전에, 셸 명령과 요청 조회 한 번씩으로)

- **모드**: 인자가 `auto`이면 **자동**(예약 작업 전용), `auto chain`이면 **이어 달리기**(자동과 같고 0단계 1만 같은 폴더의 `chain.md` '2'를 따른다), 첫 인자가 `spec`이면 **명세 모드**(`spec-mode.md`만 따르고 이 0단계의 나머지는 하지 않는다), 그 밖에는 **수동**(사용자가 직접 입력).
- **실행 위치**: 환경 변수 `CLAUDE_CODE_REMOTE`가 `true`이면 **클라우드**(Ubuntu, bash, 저장소를 새로 clone한 VM), 아니면 **PC**(Windows). 클라우드 VM은 세션이 끝나면 사라지므로 **push하지 않은 커밋과 미커밋 변경은 잃는다.**
- 잠금은 PC와 클라우드가 함께 보도록 원격 브랜치 `next-lock`에 둔다. 모든 조작은 `bash tools/next-lock.sh <명령>`으로 한다(PC에서도 Bash 도구로 실행). 원격 `origin`이 없으면 스크립트가 같은 규칙을 로컬 브랜치에 적용한다.
- 나머지 조정 파일은 `.claude/` 아래에 있고 Git에서 제외된다(그 기기 안에서만 의미가 있다).

| 위치 | 내용 | 쓰는 쪽 |
|---|---|---|
| 원격 브랜치 `next-lock`의 `lock` | `token`, `host`(`pc:<이름>`/`cloud:<세션>`), `mode`, `id`, `step`, `updated` | `tools/next-lock.sh` |
| 원격 브랜치 `next-lock`의 `pending-tags` | 클라우드가 만들지 못한 검증 태그(`<태그> <커밋>`) | `tools/next-lock.sh tag-later` / `flush-tags` |
| 원격 브랜치 `next-lock`의 `spec-claims` | 명세 모드가 점유한 ID(`<ID> <token> <host> <updated> <epoch>`) | `tools/next-lock.sh claim` / `claim-refresh` / `unclaim` |
| `.claude/next.manual` | 사용자가 이 기기에서 마지막으로 프롬프트를 입력한 시각 | 훅(`.claude/hooks/mark-manual.sh`)이 자동 기록 |
| `.claude/next.stop` | 멈춘 이유, ID, 시각, 사용자가 할 일 | 멈춤 조건에 걸린 `/next` |
| 원격 브랜치 `next-lock`의 `stop` | 공용 멈춤 표시(`<host> <KST 시각> <이유 첫 줄>`) — `next.stop`의 기기 공용 사본 | `tools/next-lock.sh stop-set` / `stop-clear` |
| 작업 기록 `control` 컬렉션 | 자동/수동 토글(`auto`), 지금 도는 `/next`(`runner`), 마지막 예약 확인(`tick`) | 페이지 '자동 운전' 탭·키워드 세션·`/next` (같은 폴더의 `auto-toggle.md`) |

- **공용 멈춤 표시** (사용자 승인 2026-11-19, 클라우드 예비 실행 준비 — 클라우드 VM은 실행마다 새로 만들어져 `next.stop`이 남지 않는다): 이 스킬과 같은 폴더 문서에서 `next.stop`을 **쓸 때는 항상** `bash tools/next-lock.sh stop-set "<ID> <이유 첫 줄>"`도 하고, **지울 때는 항상** `bash tools/next-lock.sh stop-clear`도 한다(PC·클라우드 모두). 둘 중 하나라도 있으면 멈춤 표시가 있는 것으로 본다(아래 4). 원격 접근 실패는 멈춤 조건이 아니다 — 보고에 한 줄 적는다.

아래 순서로 확인하고, **끝내라고 된 경우 한 줄만 남기고 바로 끝낸다**(Notion은 읽지 않는다).

- **할 일 없음 간격** (자동만, PC, 사용자 승인 2026-11-16 — 결정 `d-20261116-setup-token-idle-tick`): 아래 0보다 먼저, 다른 도구를 부르기 전에 셸 한 번으로 본다. `.claude/next.idle`(남은 ID 없음으로 멈춘 시각)이 있고 그 시각이 60분 이내면 아래 3단계의 **반영 대기 확인**만 한다(사용자 지시 2026-11-17 — 아티팩트에서 버튼을 누른 것은 다음 15분 예약이 받는다. 읽기 6번과 셸 2번, Notion·Git은 보지 않는다). 하나라도 있으면 `next.idle`을 지우고 0부터 그대로 한다. 없으면 `할 일 없음 — 1시간 간격(다음 확인 <시각+60분>)` 한 줄만 남기고 끝낸다(`control/tick`도 쓰지 않는다). 60분이 지났으면 파일 시각을 지금으로 고치고(`date -Iseconds > .claude/next.idle`) 아래를 그대로 한다. 파일은 남은 ID 없음으로 멈출 때 쓰고(4단계), 할 일이 생기면 지운다: 요청·그림 요청·화면 반영 요청을 처리하기 시작할 때, 진행할 ID를 골랐을 때, 수동 `/next`·`/next spec`·`#자동` 키워드를 받았을 때. 예약 일정(15분) 자체는 바꾸지 않는다 — 무인 실행은 앱 예약을 바꾸지 못해 되돌릴 수 없기 때문이다.

0. **원격과 맞추기** (원격 `origin`이 있을 때): `git fetch origin --prune`. 현재 브랜치가 `main`이고 미커밋 변경이 없으면 `git merge --ff-only origin/main`. fast-forward가 안 되면(로컬 `main`에 push하지 않은 커밋이 있고 원격도 앞서 있음) `main이 원격과 갈라짐` 후 끝낸다(`next.stop`에 적는다).
1. **수동 작업 중 · 클라우드 예비 실행** (자동만): 같은 폴더의 `auto-toggle.md`를 읽고 '2-1'대로 판단한다(클라우드의 자동 실행은 PC가 꺼졌을 때만 일하는 예비 실행이다 — '2-1' 첫 줄, 사용자 승인 2026-11-19. 사용자 지시 2026-11-15 — 토글 `control/auto`가 `auto`면 계속, 켜 둔 `manual`이면 끝냄, 그 밖에는 `next.manual` 15분 규칙(사용자 지시 2026-11-30 — 60분에서 줄임), 이어 달리기는 `chain.md` '2'). 끝내든 계속하든 `control/tick`을 한 번 쓴다.
2. **다른 실행이 작업 중**: `bash tools/next-lock.sh acquire <mode> - start`의 결과로 판단한다.
   - `ACQUIRED <token>`: 잠금을 얻었다. `token`을 이 세션 동안 기억하고, **PC면 같은 폴더 `lock.md`의 '작업 폴더 점검'을 먼저 한 뒤** `control/runner`를 `running`으로 쓰고(`auto-toggle.md` '2-2', 수동 실행은 이때 `auto-toggle.md`를 읽는다) 3으로 간다. `TAKEOVER`도 같다.
   - `BUSY <host> <mode> <id> <step> updated=… age=<분>m token=<t>` (종료 코드 3): `host`가 이 PC이고 `age`가 15분 이상이면(사용자 지시 2026-11-30 — 30분에서 줄임) 같은 폴더 `lock.md`를 읽고 따른다(세션 확인 → 끝났고 최근 15분 안에 수정된 파일이 없으면 넘겨받기). 그 밖에는 `lock.md`를 읽지 않고 `다른 실행이 작업 중(<host>, <mode>, <id> <step>)` 후 끝낸다. 수동이면 그 세션을 멈추라고 안내만 한다.
   - `STALE … reason=<age|reboot> token=<old>` (종료 코드 5): 같은 폴더 `lock.md`를 읽고 따른다(넘겨받기 조건, 클라우드가 PC 잠금을 넘겨받을 때의 `pc-takeover` 기록).
   - 종료 코드 2(원격 접근 실패 등): 환경 오류로 멈춘다(`next.stop`은 쓰지 않는다).
   - 이 단계 뒤로 끝낼 때는 항상 `control/runner`를 `idle`로 고친 뒤(`auto-toggle.md` '2-2') `bash tools/next-lock.sh release <token>`을 먼저 한다. 이 문서의 다른 곳에서 `release`할 때도 같다.
3. **대기 중인 요청 · 반영 대기 확인** (사용자 지시 2026-11-17 — 아티팩트에서 고치고 버튼을 누른 것은 모두 다음 `/next`가 받아 `main`에 넣고, 다음 빌드에 들어가게 한다): 아래 여섯 곳을 이 순서로 읽는다. 중첩 필드(`review.status`·`apply.status`)는 `query` 조건이 서버에서 거절되므로(`where_field`) 그 둘은 `out_dir`로 파일에 저장해 셸로 거른다. 내용이 대화에 실리지 않는다.

   | 순서 | 아티팩트 · 컬렉션 | 버튼 | 읽는 법 | 있으면 |
   |---|---|---|---|---|
   | 1 | 작업 기록 `requests` | (요청 남기기) | `query` `status not-in [in_progress, done, held, needs_confirm]`, 최대 20 — `open`이 아닌 다른 값(`pending` 같은 오타)도 잡는다(2026-12-10 사용자 지시 — 세션이 `pending`으로 남긴 병합 요청이 하루 묻힌 일) | `open`이 아닌 것은 먼저 `open`으로 고친 뒤 `requests.md`대로 처리(핫픽스 먼저) |
   | 2 | 화면 구도 보드 `asks` | 다 그렸음 | `query` `status == drawn`, 최대 10 | `board-asks.md` '4. 반영' |
   | 3 | 화면 구도 보드 `screens` | 반영 요청 보내기 | `query` `updatedBy == page`(페이지가 쓸 때마다 붙임), 최대 100, `out_dir: build/pending` | `board-screens.md` '4. 반영 요청 처리' |
   | 4 | 도감 보드 `proposals` | 제안 남기기·수치표 '반영 요청' | `query` `status == requested`, 최대 10 | `kind == "balance"`는 `board-catalog.md` '4. 수치표', 그 밖은 '3. 제안 처리' |
   | 5 | 스테이지 편집기 `tables` | 반영 요청 | **지금은 읽지 않는다** — 아직 이 게임에 없음(`artifacts.md` '스테이지 편집기'). 맞춘 뒤 되살릴 읽는 법: `list`(2건), `out_dir: build/pending` | `stage-editor.md` '2. 반영 요청 처리' |
   | 6 | 작업 기록 `decisions` (재검토 대기열, 2026-12-10 사용자 지시 SETUP review-queue) | 사후 확인(승인·재검토·되돌림) | `query` `status in [review, reverted, approved]`, 최대 300, `out_dir: build/pending-review` → 셸 한 번 `python3 tools/review_queue.py build/pending-review` | `QUEUE`면 `run.md` '재검토 대기열'(1단계에서 처리) |

   - **병합 안 된 브랜치** (2026-12-10 사용자 지시 — 커밋만 하고 병합이 빠진 브랜치가 빌드에서 빠졌던 일): 표를 읽은 뒤 셸 한 번 `bash tools/unmerged.sh --min-hours=12`(0의 fetch 뒤라 원격이 최신). `NONE`이 아니면 처리할 일이 있는 실행이다(4의 멈춤 표시·`next.idle`·'남은 ID 없음'으로 끝내지 않는다). 브랜치마다 같은 이름의 작업 트리·세션이 아직 일하는지(`git worktree list`, 잠금 `status`의 점유) 보고, 쉬는 것만 `operations.md` 'Git 세부'대로 `main`을 들여 전체 테스트 → 리뷰가 없던 코드는 code-reviewer → `main` fast-forward한다. 판단할 수 없으면(옛 부분 구현이 뒤에 다시 구현됨 등) 지우지 말고 보고와 작업 기록 `requests`(`status: open`, `kind: other`)에 한 줄 남긴다. `claude/…`·`keep/…`는 보지 않는다(스크립트가 거른다).
   - 링크: 작업 기록 __WORK_LOG_URL__, 화면 구도 보드 __SCREEN_BOARD_URL__, 도감 보드 __CODEX_URL__, 스테이지 편집기 __STAGE_EDITOR_URL__.
   - 6은 다른 다섯 곳과 달리 여기서 처리하지 않고 `run.md`로 넘긴다. 다만 `QUEUE`이면 이 실행은 **할 일이 있는 실행**이다(아래 4의 멈춤 표시·`next.idle`·'남은 ID 없음'으로 끝내지 않는다).
   - 3을 읽은 뒤(5는 보류라 읽지 않는다) 셸 한 번: `python3 tools/pending_scan.py build/pending` → `NONE` 또는 `PENDING screens=<id,…> tables=<id,…>`(다 본 뒤 폴더를 지운다). `screens`·`tables` 문서는 처리할 때 그 id만 `get`으로 다시 읽는다.
   - 있는 것만 위 순서대로 처리하고, 해당 규칙 문서는 그때만 읽는다. 없는 것의 문서는 읽지 않는다.
   - 처리하기 시작하면 `.claude/next.idle`을 지운다. 처리는 1단계(ID 진행)보다 먼저 하고, 반영으로 `main`에 병합하면 `artifact-sync.md`와 5단계 **빌드 맞추기**가 이어진다.
   - 사용자에게 돌려주는 결과(`response`·`result`)에는 반영 커밋과 함께 `다음 빌드에 들어감`(PC에서 빌드했으면 빌드 폴더 이름)을 적는다. 명세로 넘긴 것은 `명세 재작업: <ID>`.
   - `main` 병합으로 도감 원본 파일이 바뀌면 `board-catalog.md` '2. 사본 갱신'을 한다(`artifact-sync.md`).
4. **멈춤 표시** `next.stop`이 있거나 `bash tools/next-lock.sh status`에 `STOP` 줄이 있으면(공용 멈춤 표시, 2의 잠금 결과와 따로 셸 한 번)
   - 3에서 처리할 요청이나 반영 대기(표의 여섯 곳 어느 것이든 — 6의 재검토 대기열 포함)가 있으면 끝내지 않는다(요청이 멈춘 이유를 풀 수 있고, 아티팩트 반영은 멈춘 ID와 무관하게 진행한다). 요청을 처리한 뒤에도 이유가 남아 있으면 그때 끝낸다.
   - 자동: `멈춤 표시 있음: <이유 첫 줄>` 후 끝낸다.
   - 수동: 내용을 사용자에게 보여 주고 파일을 지우고 `stop-clear`한 뒤 계속한다(사용자가 자리에 있으므로 필요한 결정은 직접 묻는다).
5. **`main`에 미커밋 변경**: 현재 브랜치가 `main`이고 `git status --short`가 비어 있지 않으면 `main에 미커밋 변경 있음` 후 끝낸다. 다른 세션 작업일 수 있으니 `next.stop`은 쓰지 않는다.
6. **대기 태그·남은 브랜치 정리** (PC만, 원격이 있을 때): `bash tools/next-lock.sh status`에 `PENDING-TAGS`가 있으면 `bash tools/next-lock.sh flush-tags`로 태그를 만들고 push한다. `git branch -r --merged origin/main`에 남은 작업 브랜치(`<id>/…`·`setup/…`·`hotfix/…`·`rework/…`, 클라우드는 삭제할 수 없어 남긴 것)가 있으면 `git push origin --delete <이름>`으로 지운다. `claude/…`·`keep/…`(끊긴 실행의 보관, 사용자가 확인) 같은 다른 브랜치는 건드리지 않는다. 결과는 보고에 적는다.

## 0단계를 통과했으면

바로 끝내지 않는 실행만 같은 폴더의 `run.md`를 읽고 이어 간다(진행 중 지킬 것, 1~6단계: 상태 읽기·ID 정하기·잠정 채택·다음 단계 표·`main` 빨간불·멈춤 조건·끝내기·명세 모드). 0단계에서 끝낸 실행은 읽지 않는다(2026-11-17 토큰 절약, 결정 `d-20261116-setup-token-next-gate-split`).

CLAUDE.md에서 옮긴 운영 규칙은 같은 폴더의 `operations.md`(이어 하기·ID별 문서·작업 폴더·원격 동기화)와 `artifacts.md`(아티팩트 공통·작업 기록·보드·도감·편집기·반영)에 있다(2026-11-19 SETUP 토큰 절약). 단계 문서가 필요한 부분을 이미 담고 있으므로 단계 문서에 없는 판단이 필요할 때만 읽는다.
