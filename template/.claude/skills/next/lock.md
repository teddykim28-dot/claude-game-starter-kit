# /next 잠금 세부 (BUSY · STALE · 세션 확인 · 작업 폴더 점검)

> `SKILL.md` 0단계 2에서 옮긴 내용(2026-11-19 SETUP 토큰 절약 — 바로 끝나는 예약 실행이 읽지 않게). 문장은 그대로이고 규칙은 바뀌지 않았다. "아래"는 이 파일 안, "1단계 3"·"3"은 `SKILL.md` 0단계를 말한다.

읽는 때: `acquire`(또는 `takeover`) 결과가 `STALE`일 때, `BUSY`이고 `host`가 이 PC이며 `age`가 15분 이상일 때, PC에서 `ACQUIRED`·`TAKEOVER`를 얻은 직후(작업 폴더 점검).

- `BUSY <host> <mode> <id> <step> updated=… age=<분>m token=<t>` (종료 코드 3): `host`가 이 PC이고 `age`가 15분 이상이면(사용자 지시 2026-11-30 — 30분에서 줄임) **세션 확인**(아래)을 한다. 그 세션이 끝난 것으로 확인되고 `git status --short`에 나온 파일 중 15분 이내에 수정된 것이 없으면 끊긴 실행으로 보고 `bash tools/next-lock.sh takeover <t> <mode> - start`로 넘겨받는다(보고에 `끊긴 실행 넘겨받음(세션 끝남, <age>분)`). 세션 확인이 '끝남'이어도 15분 이내에 수정된 파일이 있으면 넘겨받지 않고 아래 '그 밖'과 같이 끝낸다 — 하위 에이전트가 도는 동안 메인 세션이 '실행 중 아님'으로 보일 수 있어서다(기준을 15분으로 줄이며 넣은 보완). 그 밖에는 `다른 실행이 작업 중(<host>, <mode>, <id> <step>)` 후 끝낸다. 수동이면 그 세션을 멈추라고 안내만 한다.
- `STALE … reason=<age|reboot> token=<old>` (종료 코드 5): 끊긴 실행으로 보고 `bash tools/next-lock.sh takeover <old> <mode> - start`로 넘겨받는다(보고에 이유와 함께 적는다). 여기서 `BUSY`가 나오면 끝낸다. 단:
  - `reason=age`이고 `host`가 이 기기면 먼저 **세션 확인**을 해서 그 세션이 아직 실행 중이면 BUSY와 같이 끝낸다. 세션을 확인할 수 없으면 `git status --short`에 나온 파일 중 15분 이내에 수정된 것이 있을 때(하위 에이전트가 작업 중이라는 신호) BUSY와 같이 끝낸다.
  - `reason=reboot`(이 PC가 잠금을 쓴 뒤 다시 켜짐 — 전원 차단·재부팅)은 확인 없이 넘겨받는다.
  - **다른 기기의 PC 잠금**(`host`가 `pc:`이고 이 기기가 아님 — 클라우드나 다른 PC가 넘겨받는 경우, 2026-11-30)을 넘겨받았으면 그 PC 디스크에 push 안 한 작업이 남았을 수 있다. 작업 기록 `errors`에 `e-<YYYYMMDD>-setup-pc-takeover-<잠금 id 소문자, 없으면 none>`로 한 건 남긴다(`feature: SETUP`, `kind: "pc-takeover"`, `symptom`: `<클라우드|넘겨받은 PC 이름>가 PC 잠금을 넘겨받음(<잠금 host> <id> <step>, 마지막 갱신 <KST>)`, `cause`: `PC 실행이 <age>분 동안 갱신 없음(전원 차단·앱 종료 추정)`, `status: open`). 잠금을 넘겨준 그 PC가 돌아와 '작업 폴더 점검'을 하면 그 `/next`가 닫는다.
- **세션 확인** (PC만): `control/runner`를 `get`해 `state == running`이고 `host`·`id`·`step`이 잠금과 같고 `session`이 있으면, `mcp__ccd_session_mgmt__get_session`(지연 도구라 `ToolSearch`)으로 그 세션을 본다. 세션이 없거나 진행 중(응답 생성·도구 실행·권한 대기)이 아니면 **끝남**, 진행 중이면 **실행 중**이다. runner가 잠금과 맞지 않거나 `session`이 비었거나 도구가 없으면 **확인할 수 없음**이다. (Windows '빠른 시작'으로 끄고 켜면 가동 시간이 이어져 스크립트가 `reboot`를 못 잡으므로 이것으로 본다.)
- **작업 폴더 점검** (PC만, 잠금을 잡은 직후): `bash tools/folder-check.sh`. 끊긴 실행이 남긴 Git 잠금 파일과 작업 브랜치를 정리한다(동작은 스크립트 머리말).
  - `RESULT OK`: 계속. `GITLOCK-REMOVED`·`BRANCH-FF`·`BRANCH-PUSHED`·`BRANCH-DONE` 줄이 있으면 보고에 한 줄로 적는다. `GITLOCK-LEFT`(git이 돌고 있거나 10분 이내라 지우지 않음)도 보고에 적고 계속하되, 뒤의 git 명령이 그 잠금 파일 때문에 실패하면 환경 오류로 멈춘다(`next.stop`에 파일 경로).
  - `RESULT KEPT`: 다른 기기가 이어 간 브랜치에 이 폴더에만 있던 작업(미커밋·안 올린 커밋)을 `keep/<브랜치>-<KST 시각>`으로 보관해 push하고 `main`으로 옮겼다. 멈추지 않고 이어 간다(이어 하기는 Notion 상태와 원격 브랜치 기준). 작업 기록 `decisions`에 `d-<YYYYMMDD>-setup-keep-<보관 브랜치 끝 키>`로 남긴다(`feature`: 그 브랜치의 ID, `situation`: `KEPT` 줄, `choice`: `보관 후 원격 기준으로 이어 감`, `scope`: 보관 브랜치, `status: agent`). 사용자가 `review`로 바꾸고 `note`에 원하는 것(예: 보관 작업 반영)을 적으면 다음 `/next`가 처리한다. `keep/…`는 지우지 않는다.
  - `RESULT STOP <이유>` (종료 코드 6): 멈춤 조건이다. `next.stop`에 이유를 적고 끝낸다(runner를 `idle`로 고친 뒤 `release`).
  - 종료 코드 2: 환경 오류로 멈춘다.
  - 1단계 3에서 읽은 `errors` 중 `kind == "pc-takeover"`이고 `open`인 것이 있으면 이 점검 결과(`RESULT` 줄과 `KEPT` 보관 브랜치)를 `fix`에 적고 `resolved`로 바꾼다(PC 실행만. `symptom`에 잠금 host가 적혀 있으면 그 host가 이 PC일 때만 — 다른 PC의 폴더는 이 점검이 보지 못한다).
