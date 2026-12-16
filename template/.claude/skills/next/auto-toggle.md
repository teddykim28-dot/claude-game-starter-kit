# 자동/수동 토글 (자동 실행·잠금을 잡은 `/next`·키워드를 받은 세션이 읽는다)

사용자 지시(2026-11-15): 자동 실행을 토글로 끄고 켠다.
- **끄면(수동)** 새 자동은 시작하지 않고, 도는 중인 자동은 지금 단계를 마무리한 뒤 비켜 준다. 지금 무엇이 도는지 보여 준다.
- 수동은 마지막 입력(또는 끈 시각) 뒤 **15분** 동안 입력이 없으면 저절로 풀려 기본으로 돌아간다(사용자 지시 2026-11-30 — 1시간에서 15분으로 줄임. 기본 규칙의 `next.manual` 기준도 60분에서 15분으로 같이 줄였다).
- **켜면(자동)** 이어 달리기가 바로 시작되고, 다시 끌 때까지 사용자가 입력해도 15분 규칙을 보지 않는다(추천안 채택, 사용자 승인 2026-11-15).
- 토글은 작업 기록 페이지의 **자동 운전** 탭(폰·PC)과 PC 세션 입력 키워드 `#자동`·`#수동`·`#수동지금`으로 한다. 페이지에서 켜면 다음 15분 예약 때 시작된다(페이지는 PC 예약 작업을 실행할 수 없다).

## 1. 상태 문서 (작업 기록 아티팩트, 컬렉션 `control`)

작업 기록 __WORK_LOG_URL__ 의 `control` 컬렉션(쓰기는 소유자만). `ArtifactData` `query`(컬렉션 `control`, 조건 없음)를 한 번 하면 세 문서와 `version`을 함께 받는다. 쓸 때는 받은 `version`을 `if_version`으로 넘기고, 쓰기 결과의 새 `version`을 기억해 다음 쓰기에 쓴다. 충돌하면 다시 읽고 한 번만 더 쓴다. 문서가 없으면 `if_version` 없이 만든다.

| 문서 | 쓰는 쪽 | 필드 |
|---|---|---|
| `control/auto` | 페이지 토글, 키워드 세션 | `mode`(`auto` \| `manual`), `at`(바꾼 시각, epoch ms), `by`(`page` \| `keyword`) |
| `control/runner` | 메인 잠금을 잡은 `/next`(모든 모드, 명세 모드 제외) | `state`(`running` \| `idle`), `host`, `mode`(`auto` \| `auto chain` \| `manual`), `id`, `step`, `branch`, `session`(`local_…` 또는 빈 값), `title`, `link`(`get_session`의 `link`, 앱에서 여는 링크), `startedAt`, `updatedAt`, `endedAt`, `result`(끝날 때 한 줄) |
| `control/tick` | 자동 실행(`auto`·`auto chain`)의 0단계 1 | `at`, `result`(한 줄), `effective`(`auto` \| `manual` \| `default`), `manualAt`(`next.manual` 시각 epoch ms 또는 null), `resumeAt`(수동이 풀리는 시각 epoch ms 또는 null) |

- 시각은 모두 epoch ms(UTC). `next.manual`은 `date -d "$(cat .claude/next.manual)" +%s%3N`으로 바꾼다.
- **"지금"은 쓰기 직전에 셸에서 `date +%s%3N`을 실행한 값을 그대로 쓴다**(`at`·`startedAt`·`updatedAt`·`endedAt` 모두). 날짜·시각을 보고 머릿속으로 epoch를 계산하거나, 한국 날짜에 UTC 시각을 붙여 만들지 않는다(2026-11-17 PC `tick.at`가 KST 날짜 + UTC 시각으로 하루 앞서 적힌 일). `resumeAt`처럼 더하는 값은 `echo $(( $(date +%s%3N) + 900000 ))`(15분)처럼 셸 산술로 구한다. 끝자리 밀리초가 `000`이면 손으로 만든 값일 수 있으니 다시 구한다.
- 작업 기록 쓰기·읽기 실패는 멈춤 조건이 아니다. 읽기에 실패하면 `control/auto`가 없는 것으로 보고(기본 규칙) 보고에 한 줄 적는다.

## 2. 자동 실행이 따르는 규칙

### 2-1. 시작할 때 (SKILL.md 0단계 1, `auto`·`auto chain`만)

`control` 컬렉션을 `query`로 읽는다.

**클라우드 예비 실행** (클라우드의 `auto`만, 사용자 승인 2026-11-19): 클라우드 루틴의 `/next auto`는 PC가 꺼졌을 때만 일한다. 평소에는 PC의 15분 예약이 일하고, 클라우드가 같은 일을 매시간 다시 읽지 않게 하기 위해서다. 아래 표보다 먼저 본다.
- 읽기에 실패하면 `작업 기록 읽기 실패 — 클라우드 예비 실행 안 함` 후 끝낸다(PC 가동 여부를 모르면 비켜 준다).
- `control/tick.at`이 90분 이내면 `PC 가동 중(마지막 확인 <tick.at의 KST 시각>) — 클라우드 예비 실행 안 함` 후 끝낸다. PC는 예약마다(할 일 없음 간격 중에는 1시간마다) `tick`을 쓰므로, 90분 넘게 없으면 PC가 꺼졌거나 앱이 닫힌 것으로 본다.
- 클라우드 자동 실행은 **`control/tick`을 쓰지 않는다**(쓰면 PC가 켜진 것처럼 보여 다음 클라우드 실행이 비켜 준다). 끝내든 계속하든 마찬가지다.
- 90분을 넘었으면 아래 표대로 판단한다(`next.manual`은 클라우드에 없으므로 `L = 0`).

`M = control/auto.mode`, `T = control/auto.at`, `L = next.manual 시각`(없으면 0)으로:

| 조건 | 결과 |
|---|---|
| `M == auto` | 계속(`next.manual`·`next.chain`을 보지 않는다). `effective: auto` |
| `M == manual`이고 `지금 − max(T, L) < 15분` | `수동 전환 중(<resumeAt 시각>까지)` 후 끝낸다. `effective: manual`, `resumeAt = max(T, L) + 15분` |
| 그 밖(`M == manual`이 풀렸거나 문서 없음) | 기본 규칙(15분 규칙, 사용자 지시 2026-11-30): `auto`는 `L`이 15분 이내면 `수동 작업 중` 후 끝낸다. `auto chain`은 `chain.md` '2'. `effective: default`, 끝낼 때 `resumeAt = L + 15분` |

결과와 관계없이 `control/tick`을 한 번 쓴다(PC만 — 위 '클라우드 예비 실행'. `result`는 `수동 전환 중` · `수동 작업 중` · `계속` 중 하나). 끝내는 경우는 이 쓰기 뒤에 끝낸다.

### 2-2. 잠금을 잡고 놓을 때 (모든 `/next`, 명세 모드 제외)

- `ACQUIRED`/`TAKEOVER` 바로 뒤: `control/runner`를 `state: running`, `host`, `mode`, `id: "-"`, `step: start`, `branch`(현재 브랜치), `session`, `title`, `startedAt`·`updatedAt`(지금), `endedAt: null`, `result: ""`로 쓴다(`set`). `session`·`title`·`link`는 PC에서 `mcp__ccd_session_mgmt__get_session`(`"self"`, 지연 도구라 `ToolSearch`)로 얻고, 없으면 빈 값.
- 잠금 `refresh <token> <id> <step>`마다: `control`을 `query`로 읽고 `control/runner`의 `id`·`step`·`branch`·`updatedAt`을 고친다(`update`). 자동이면 같은 읽기로 아래 2-3을 확인한다.
- `release` 바로 앞: `control/runner`를 `state: idle`, `endedAt`, `result`(보고의 `멈춘 이유` 한 줄, 예 `STAGE-03 검증 완료`·`수동 작업 중`)로 고친다. 0단계 2 전에 끝난 실행(잠금을 못 잡음)은 runner를 건드리지 않는다.
- `LOST`로 멈출 때는 runner를 건드리지 않는다(넘겨받은 쪽이 쓴다).

### 2-3. 단계 끝에서 비켜 주기 (`auto`·`auto chain`만)

잠금 `refresh` 때 읽은 `control/auto`가 `mode == manual`이고 `at`이 이 실행의 `startedAt`보다 나중이면(이 실행이 시작된 뒤 사용자가 껐음) 다음 단계로 가지 않고 비켜 준다.

1. 지금 단계는 이미 Notion 상태·커밋에 반영돼 있다(refresh는 단계를 반영한 뒤 한다). 작업 브랜치에 push하지 않은 커밋이 있으면 push한다. 브랜치는 바꾸지 않는다 — 다음 `/next`가 Notion 상태와 브랜치로 이어 간다.
2. `[개발]<ID>` 페이지 '남은 일'에 `수동 전환으로 <단계> 뒤 비켜 줌 — 작업 브랜치 <이름>`을 한 줄 적는다.
3. `control/runner`를 `state: idle`, `result: 수동 전환으로 비켜 줌 — <ID> <단계> 뒤, 브랜치 <이름>`으로 고치고 잠금을 `release`한다. `next.stop`은 쓰지 않는다.
4. 세션 이름은 `[삭제 가능] <ID> 수동 전환으로 비켜 줌`. 이어 달리기는 하지 않는다.
5. 보고의 `멈춘 이유`에 `수동 전환(비켜 줌)`, `다음 /next가 할 일`에 이어 갈 단계를 적는다.

하위 에이전트가 일하는 중간에는 끼어들지 않는다. 그래서 끈 뒤 비켜 줄 때까지 지금 단계 길이만큼 걸린다(바로 멈추려면 `#수동지금`).

## 3. 키워드 (훅 `.claude/hooks/auto-toggle.sh`가 알려 준 세션이 한다)

훅의 알림 줄에 `지금 잠금:`이 함께 온다. 키워드 절차를 먼저 하고 나머지 요청을 처리한다. 사용자에게 결과를 한국어로 짧게 보고한다.

### `#자동`

1. `control/auto`를 `{mode: "auto", at: 지금, by: "keyword"}`로 쓴다. `.claude/next.idle`이 있으면 지운다(SKILL.md 0단계 '할 일 없음 간격').
2. 잠금이 `FREE`이면(PC만) `ToolSearch`로 `mcp__scheduled-tasks__run_scheduled_task`를 불러와 `next-chain`을 연다. 잠금이 자동 실행에 잡혀 있으면 열지 않고 `이미 자동이 도는 중`으로 보고한다. 수동 세션이 잡고 있으면 열지 않고 `수동 세션(<host> <id> <step>)이 잡고 있음 — 그 세션이 놓으면 15분 예약이 시작`으로 보고한다.
3. 거절(이미 실행 중, 꺼짐)은 그대로 보고한다. 클라우드는 예약 작업이 없으므로 `PC의 다음 15분 예약 때 시작`으로 보고한다. 예약 작업을 등록하지 않은 보조 PC(`docs/pc-setup.md`)도 같다(`노트북의 다음 15분 예약 때 시작`).
4. 이 키워드는 `next.manual`에 기록되지 않는다(`mark-manual.sh`).

### `#수동`

1. `control/auto`를 `{mode: "manual", at: 지금, by: "keyword"}`로 쓴다.
2. 지금 도는 것을 보여 준다: 훅이 준 잠금 줄, `control/runner`(ID·단계·브랜치·세션·마지막 갱신). runner에 `session`이 있으면 `mcp__ccd_session_mgmt__get_session`으로 실행 중인지 확인한다. 세션은 `[제목](#<session>)`으로 링크한다.
3. 안내: 자동이 돌고 있으면 `이 단계가 끝나면 비켜 줍니다(바로 멈추려면 #수동지금)`. 15분 동안 입력이 없으면 자동으로 돌아간다는 것과 그 시각.
4. 잠금이 잡혀 있는 동안 이 폴더의 Git 작업은 여전히 하지 않는다(`operations.md` '작업 폴더 하나 = 작업자 하나').

### `#수동지금`

1. `#수동` 1·2와 같다.
2. 잠금이 **이 PC의 자동 실행**(`HELD pc:<이 PC> auto …`)이고 runner의 `session`이 실행 중이면 `mcp__ccd_session_mgmt__stop_session`으로 그 세션을 멈춘다(키워드가 사용자의 명시 지시다). 수동 세션·다른 기기·클라우드가 잡은 잠금은 멈추지 않고 그대로 보고한다.
3. 멈춘 뒤 잠금을 풀어 준다: `bash tools/next-lock.sh status` 다음 `git show refs/remotes/origin/next-lock:lock`에서 `token=`을 읽어 `takeover <그 token> manual - stop` → 받은 새 토큰으로 바로 `release`.
4. 이 폴더의 `git branch --show-current`와 `git status --short`를 보여 준다(하위 에이전트가 쓰다 만 변경이 남아 있을 수 있다). 고치거나 지우지 않는다 — 다음 `/next`가 Notion 상태와 브랜치로 이어 간다(`구현 중` + 미커밋 변경이면 implementer 재개).
5. `control/runner`를 `state: idle`, `result: #수동지금으로 멈춤 — <ID> <단계>, 브랜치 <이름>, 미커밋 <n>개`로 고친다.
