> 아이템·용병·몬스터 카드(1~3절)는 아직 이 게임에 없음 — 데이터 표 명세가 검증 완료되면 맞춘다. **지금 쓰는 것은 4절 수치표**(2026-11-25 사용자 지시).

# 도감 보드 — 사본 갱신 · 제안 처리 (사본을 갱신하거나 제안을 처리할 때만 읽는다)

사용자 지시(2026-11-16, 채팅 '아이템 캐릭터도 아티팩트로 관리 해야 하는 지' → 메인 검토 뒤 '권장 사항으로 모두 진행'): 아이템·용병·몬스터 데이터의 **원본은 저장소 JSON(`data/`)에 둔다.** 아티팩트는 그 사본을 모아 보고 바꿀 값을 **제안**하는 도감이다.

- 보드: __CODEX_URL__ — `ArtifactData`로 읽고 쓴다.
- **보드는 게임 규칙의 근거가 아니다.** 규칙의 기준은 계속 Notion 게임 흐름·시스템 명세, 값의 기준은 저장소 JSON이다.
- **메인 세션만 쓴다.** 하위 에이전트는 보고에 담아 돌려준다.

## 1. 컬렉션

| 컬렉션 | 내용 | 쓰는 쪽 |
|---|---|---|
| `entries/<kind>-<id>` | `kind`: `item`·`merc`·`monster`. 이름·능력치(`stats`, 용병은 `growth`)·외형(`look`)·강화·드롭·필수 동작·원본 파일(`files`)·사본 커밋(`commit`) | Claude (접근 규칙: 편집자 이상만 씀) |
| `meta/catalog` | 사본 커밋·시각·건수, `pending`(진행 중 안내 문장 목록, 보드 위에 보임) | Claude |
| `meta/anim` | 동작 사전(`actions`)·역할별 필수 동작(`roles`)·출전자/몬스터 묶음(`fighterSets`·`monsterSets`) | Claude |
| `meta/craft` | 재련·찢기 표(사용자 지시 2026-11-17): 무기 종류별 공정·찢기 시간·첫 종이·도안(`weapons`), 재련 방식별 판정·수치·희귀도별 횟수(`methods`), 찢기 규칙 값·판 종류·이어 찢기(`tearRules`·`tearBoards`·`retear`). 아이템 문서에는 `refine`(그 무기의 공정·횟수·찢기 시간) | Claude |
| `proposals/<자동 id>` | 사용자 제안: `target`(entries 문서 id), `field`(예 `stats.atk`, `growth.hp`, `drops.0.chance`, `anim`, `other`), `fieldLabel`, `current`, `proposed`, `note`, `status`, `response`, `by`, `createdAt`, `files` | 사용자가 만들고, Claude는 `status`·`response`·`commit`만 고친다 |

`status`: `requested`(사용자) → `applied`(반영됨) / `spec`(명세로 넘김) / `skipped`(반영 안 함). `response`는 한국어 2줄 이내.

## 2. 사본 갱신

**언제**: `main` 병합으로 아래 파일 중 하나가 바뀌었을 때(ID 검증 완료·SETUP·hotfix·rework 모두), 제안을 반영한 뒤, 사용자가 "도감 갱신해 줘"라고 할 때.
`data/item/`, `data/merc/`, `data/monster/`, `data/party/roles.json`, `data/rarity/`, `data/enhance/`, `data/craft/`, `data/tear/`, `data/visual/weapons.json`·`actions.json`·`anchors.json`·`monster_visuals.json`·`monster/anchors.json`, 그리고 새 능력치 표(ITEM-02 구현 뒤 그 파일).

1. `python3 tools/catalog/build.py . build/catalog` → `build/catalog/writes.json`(문서마다 `file_path`).
2. `ArtifactData` `batch`(한 번에 50개까지)로 `writes.json`의 항목을 그대로 보낸다. 이미 있는 문서는 `if_version`이 필요하므로 먼저 `list`로 `entries`·`meta`의 version을 읽어 각 항목에 붙인다.
3. 사본에서 사라진 `entries` 문서는 지우지 않고 `update`로 `gone: true`를 넣는다(사용자 제안이 가리킬 수 있다).
4. `meta/catalog`의 `pending`은 그때 진행 중인 것(명세 작성 중·재작업 대기 등)을 한두 줄로 채우고, 없으면 빈 목록.
5. 새 데이터 표(예: ITEM-02 아이템 능력치)가 생기면 `tools/catalog/build.py`에 그 표를 읽는 줄을 더한다(같은 커밋). 보드 페이지가 새 필드를 보여 줘야 하면 페이지를 다시 게시한다(`Artifact` `url`로, 먼저 `read`).
6. 실패해도 멈추지 않고 보고에 한 줄 적는다.

## 3. 제안 처리 (`/next` 0단계 3에서 `proposals`의 `status == requested`를 찾았을 때)

잠금을 가진 `/next`만 저장소를 바꾼다. `/next spec`은 '명세로 넘길 것'만 한다. 사용자 본인의 제안이므로 `confirmed`로 본다.

1. 제안을 셋으로 나눈다.
   - **임시값**: 표에 이미 있는 수치·이름·희귀도·스킨 id 바꾸기(`stats.*`, `growth.*`, `strikes`, `drops.*.chance`, `name`, `rarity`, `recipe.uses`, `look.skinId`). 그 값이 속한 ID에서 `rework/<id 소문자>-codex-<짧은 요약>` 브랜치로 JSON만 고치고, 그 값을 단언하는 테스트가 있으면 기대값만 같이 고친다(run.md '화면 수치만 바꾸는 조정'과 같은 취급 — 명세 버전 그대로, 변경분만 code-reviewer). 전체 테스트 통과 뒤 `main` fast-forward 병합. 값의 범위 검사(카탈로그 검사)에 걸리면 반영하지 않고 `skipped` + 이유.
   - **명세로 넘길 것**: 역할·체형·근거리/원거리·외형 무기 바꾸기, `anim`·`other` 메모, 표에 없는 새 필드(예: ITEM-02 표가 생기기 전의 아이템 능력치). 게임 규칙이므로 코드에 바로 넣지 않는다. 그 값을 정하는 ID별로 `requests.md` rework(검증 완료 ID) 또는 명세 단계의 수정(진행 중 ID)으로 넘기고 `spec` + `response`에 "명세 재작업: <ID>". 명세 안의 새 규칙은 `(확정, 사용자 결정 <날짜> — 도감 보드)`, 수치는 `임시값`.
   - **처리하지 않을 것**: 무엇을 원하는지 알 수 없는 제안. 추측하지 않고 `status`는 그대로 두고 `response`에 "무엇을 바꿀지 메모에 적어 주세요".
2. 끝나면 제안 문서를 `update`(`if_version`): `status`, `response`(반영했으면 끝에 `다음 빌드에 들어감`), 반영했으면 `commit`. 그 뒤 2절 사본 갱신.
3. 같은 값에 제안이 여러 개면 가장 최근 것만 반영하고 나머지는 `skipped` + "더 최근 제안으로 대체".
4. 실패하면 `requested`로 두고 `response`에 이유, 오류 트래커에 기록한다.

## 4. 수치표 (사용자 지시 2026-11-25 — 지금 게임의 확률·능력치 표를 도감에서 보고 바로 고침)

도감 페이지(원본 `tools/balance/codex.html`)의 기본 탭은 **수치표**다. 저장소 `data/*.gd` 상수(전투 BTL-01, 상자 굴림 EVT-01, 감정 결과 TOWN-01, 아이템 값·돈 INV-01·INV-02, 산소 OXY-01, 칸 배치에서 센 출현 빈도)를 표로 보여 주고, 사용자는 칸에 값을 넣고 '반영 요청'을 누른다.

- 도구: `python3 tools/balance/balance.py` — `dump`(사본 `build/balance/balance.json`), `apply <변경 json>`(값 자리만 고침, 형식·범위·교차 검사 실패면 아무것도 안 쓰고 종료 코드 1), `check`(표 정의와 data/*.gd가 맞는지). 표에 새 상수를 보이려면 `build_tables()`에 줄을 더한다.
- 사본: `meta/balance` 한 문서(`tables`·`commit`·`updatedAt`·`files`). 페이지를 다시 게시할 때는 같은 사본을 페이지 옆 파일 `balance.json`으로도 올릴 수 있다(`publish_files`, `as: balance.json` — 페이지는 `updatedAt`이 더 새로운 쪽을 쓴다, 2026-12-08). 갱신 = `dump` 뒤 `ArtifactData` `set`(`file_path`, `if_version`은 먼저 `get`으로). **언제**: `main` 병합으로 `data/`가 바뀌었을 때(`artifact-sync.md`), 수치표 요청을 반영한 뒤, 빌드 직전 점검(`build.md` 0) 뒤.
- 요청 문서: `proposals`에 `kind: "balance"`, `target: "balance"`, `field`(경로, 예 `BtlData.MONSTERS.slime.hp`), `value`(형식 맞춘 값), `current`·`proposed`(글자), `unit`, `fixed`(확정값이면 true), `note`, `batch`(한 번에 보낸 묶음).

### 처리 (`/next` 0단계 3 또는 빌드 직전 점검에서 `kind == "balance"`이고 `status == requested`)

1. 같은 `field`가 여럿이면 가장 최근 것만 쓰고 나머지는 `skipped` + "더 최근 요청으로 대체".
2. `fixed == false`(임시값): 그 값이 속한 ID에서 `rework/<id 소문자>-balance-<짧은 요약>`(여러 ID면 `setup/balance-<요약>`) 브랜치로 `[{path, value}]`를 모아 `balance.py apply`. 그 값을 단언하는 테스트가 있으면 기대값만 같이 고친다(3절 '임시값'과 같은 취급 — 명세 버전 그대로, 변경분만 code-reviewer). 전체 테스트 통과 뒤 `main` fast-forward 병합. `apply`가 `REJECTED`면 그 요청만 `skipped` + 이유.
3. `fixed == true`(확정값, 예 산소): 사용자 본인의 결정으로 보고 해당 ID 명세를 개정(버전·변경 이력 `(확정, 사용자 결정 <날짜> — 도감 수치표)`)한 뒤 2와 같이 반영한다. 다른 ID 명세에 닿으면 그 페이지에 차이 표시.
4. 문서 `update`(`if_version`): `status`(`applied`/`skipped`/`spec`), `response`(반영했으면 끝에 `다음 빌드에 들어감`), `commit`. `[개발]<ID>` 진행 내용에 한 줄. 그 뒤 `meta/balance` 사본 갱신.
5. 출현 빈도(칸 배치)는 읽기 전용이다. 배치를 확률로 바꾸는 요청이 메모로 오면 EVT-01 명세 재작업으로 넘긴다(`spec`).
