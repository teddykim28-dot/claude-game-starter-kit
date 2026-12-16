> 아직 이 게임에 없음 — 데이터 표 명세가 검증 완료되면 맞춘다

# 스테이지 편집기 — 반영 요청 처리 · 기준 표 갱신 (반영 요청이 있거나 기준 표를 갱신할 때만 읽는다)

사용자 지시(2026-11-16, 채팅, 요청 `r-20261116-setup-stage-editor-apply`): 스테이지 편집기에서 사용자가 고친 스테이지·조우 표를 '반영 요청'하면 `/next`가 저장소에 옮긴다.

- 편집기: __STAGE_EDITOR_URL__ — `ArtifactData`로 읽고 쓴다.
- **편집기는 참고 표이지 게임 규칙의 근거가 아니다.** 값의 원본은 저장소 JSON(`data/stage/`, `data/flow_02/`), 규칙의 기준은 Notion 게임 흐름·시스템 명세(STAGE-01, FLOW-02 등)다.
- **메인 세션(잠금을 가진 `/next`)만 쓴다.** `/next spec`과 하위 에이전트는 쓰지 않는다.

## 1. 컬렉션

| 문서 | 필드 | 쓰는 쪽 |
|---|---|---|
| `tables/<main\|intro>` | `base`(저장소 사본 `{stages, encounters}`), `base_commit`, `draft`(사용자가 고친 표), `dir`(`data/stage` · `data/flow_02`), `memo`(파일별 `_memo`), `label`, `set_id`, `fixed_stage_ids`, `real_data_checks`, `apply{status, note, requested_at, result, commit, done_at}`, `updated_at` | `draft`·`apply.status=requested`·`apply.note`는 사용자, 나머지는 Claude |
| `ref/catalog` | `monsters[{id,hint,hp,atk,drop}]`, `drops[{id,summary}]`, `backgrounds`, `stage_names`, `intro_names`, `commit`, `updated_at` | Claude |

`apply.status`: `none` → `requested`(사용자 '반영 요청') → `applied` / `rejected`(Claude). 요청한 뒤 사용자가 다시 고치면 페이지가 `editing`으로 바꾼다.

## 2. 반영 요청 처리 (`/next` 0단계 3 반영 대기 확인에서 `tables=<id>`가 나왔을 때 — `apply.status`는 중첩 필드라 조건 조회가 안 되므로 `tools/pending_scan.py`로 찾는다)

- `apply.status == editing`(요청한 뒤 사용자가 다시 고침)은 요청이 아니다. 사용자가 다시 '반영 요청'을 누를 때까지 처리하지 않는다.

사용자 본인의 요청이므로 `confirmed`로 본다. 편집기 값은 모두 `임시값`이므로 **run.md '화면 수치만 바꾸는 조정'과 같이 취급한다** — 명세 버전을 올리지 않고, 변경분만 code-reviewer가 본다(잠정 판단, 요청 처리 2026-11-17).

1. `draft`와 `base`를 비교해 바뀐 행을 정리한다. `base_commit` 뒤에 저장소 파일이 바뀌었으면(`git log <base_commit>..main -- <dir>`) 사용자 수정과 겹치는지 본다. 겹치면 반영하지 않고 `rejected` + "저장소가 바뀜 — 편집기를 새로 고친 뒤 다시 요청해 주세요"(그 뒤 3절 갱신).
2. 브랜치: 바뀐 표가 속한 ID가 `검증 완료`면 `rework/<id 소문자>-editor-<요약>`, 그 밖(여러 ID·공통)은 `setup/stage-editor-<요약>`. `main`에서 만든다.
3. `draft`를 `<dir>/stages.json`·`encounters.json`에 저장소 형식으로 옮긴다: 한 행 한 줄, 맨 위 `_memo` 유지(`memo`에 고친 내용이 있으면 그것), 키 순서는 기존 파일과 같게.
4. `apply.note`는 사용자 지시로 읽는다. 값 조정이면 같이 반영한다. 규칙·이름·새 필드처럼 명세가 필요한 것은 반영하지 않고 `requests`처럼(그 ID의 rework 또는 명세 수정) 넘기고 `result`에 적는다.
5. 전체 테스트(`bash tools/test.sh`, 옵션 없음). 실패하거나 테스트가 기대하는 값(규칙에 닿는 값)을 바꿔야 하면 반영하지 않는다: 변경을 버리고(`git restore`, 브랜치 삭제) `apply.status = rejected`, `result`에 실패한 테스트·이유. 테스트가 단지 그 임시값을 단언하는 경우(값 표 검사)만 기대값을 같이 고친다.
6. 통과하면 커밋(`<ID>: 스테이지 편집기 반영 — <요약>` 또는 `SETUP: …`) → code-reviewer(변경분만, 반복 1회) → `main` fast-forward 병합·push·브랜치 삭제(run.md '원격 처리') → 4절 병합 뒤 갱신.
7. 편집기 문서를 `update`(`if_version`): `base = draft`, `base_commit = 병합 커밋`, `apply = {status: applied, result: 한국어 2줄 이내(끝에 `다음 빌드에 들어감`), commit, done_at, note·requested_at 그대로}`. `[개발]<ID>` 진행 내용에 한 줄.
8. 실패(쓰기 충돌·push 거절 등)는 `requested`로 두고 `result`에 이유, 오류 트래커에 기록한다. 멈춤 조건이 아니다.

## 3. 기준 표 갱신 (`main` 병합으로 원본이 바뀌었을 때 — `artifact-sync.md`가 부른다)

**언제**: `data/stage/`·`data/flow_02/`(스테이지·조우), `data/monster/`(`monsters`·`monster_stats`·`drop_tables`), `data/item/`, 배경 표(`data/visual/` 배경 파일)가 바뀌었을 때.

1. `ref/catalog`를 다시 쓴다: `monsters{id,hint,hp,atk,drop}`·`drops{id,summary}`·`backgrounds`·`stage_names`·`intro_names`·`commit`(병합 커밋)·`updated_at`.
2. 표 파일이 바뀐 `tables/<id>`마다 새 `base`·`base_commit`·`memo`를 쓴다.
   - `draft`가 옛 `base`와 같으면(사용자가 안 고침) `draft`도 새 `base`로.
   - 다르면 `draft`는 건드리지 않는다(편집기가 '바뀜'으로 보여 준다).
   - `apply.status == requested`이면 갱신을 미루고 보고에 적는다(2절이 먼저 처리한다).
3. **편집기 검사 규칙이 코드에서 바뀌면**(`Stage01Catalog` 검사, 실제 데이터 검사 AC1 등 편집기가 JS로 옮겨 둔 것) 데이터 갱신만으로는 안 맞는다. 편집기 페이지를 다시 게시해야 한다(`Artifact` `read` 뒤 `url`로 publish). 그때 못 하면 보고에 "편집기 재게시 필요 — <바뀐 검사>"를 적는다.
4. 실패해도 멈추지 않고 보고에 한 줄.
