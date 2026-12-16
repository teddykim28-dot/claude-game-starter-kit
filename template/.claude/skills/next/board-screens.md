# 게임 화면 목록 · 눌러 보기 · 반영 요청 (화면 목록을 갱신하거나 반영 요청을 처리할 때만 읽는다)

사용자 지시(2026-11-15): 화면 구도 보드에 게임에 구현된 화면을 목록으로 두고, 보드에서 버튼을 눌러 다음 화면으로 넘어가며 화면 흐름을 검증하고, 화면 배치·연결·연출을 고쳐 반영을 요청할 수 있게 한다.

- 보드: __SCREEN_BOARD_URL__ — `ArtifactData`로 읽고 쓴다. 그림 요청(`asks`)은 같은 폴더의 `board-asks.md`.
- **보드는 참고 그림이지 게임 규칙의 근거가 아니다.** 화면 목록은 코드에 있는 것을 옮긴 사본이고, 사용자가 보드에서 더한 연결·연출은 **제안**이다. 규칙의 기준은 계속 Notion 게임 흐름·시스템 명세다.
- **메인 세션만 쓴다.** 하위 에이전트는 보고에 담아 돌려준다.

## 1. 문서 `screens/<화면 id>`

화면 id는 영문 소문자 kebab(예 `intro-sword-stuck`, `lobby-ready`). 화면 = 플레이어가 보는 구성이 눈에 띄게 다른 단위(상태 기계의 상태 하나 또는 여럿).

| 필드 | 뜻 | 쓰는 쪽 |
|---|---|---|
| `group`, `groupOrder`, `order` | 묶음 이름(시작·인트로·로비·스테이지 선택·스테이지 진행·스테이지 전투·결과 …)과 순서 | Claude |
| `title`, `system`, `state` | 짧은 이름, 관련 명세 ID(쉼표로 여럿), 코드 상태 이름 | Claude |
| `start` | 새 게임이 처음 여는 화면만 `true`. 흐름 검증의 출발점이고 눌러 보기의 '처음 화면' | Claude |
| `entry` | 앱을 열 때 바로 들어오는 화면(저장 오류, 체크포인트 복귀)이면 `true`. 흐름 검증의 출발점에 더한다 | Claude |
| `board` | 이 화면의 기본 보드 ID(`b-claude-scr-<화면 id>`, 현재 구현을 옮긴 `draft` 보드) | 둘 다 |
| `related` | 같은 화면을 그린 다른 보드 ID 목록(사용자 그림, 고정본) | 둘 다 |
| `links[]` | 나가는 전환. `{id, to, how, label, cond, shape, kind, src}` — `how`: `tap`·`drag`·`auto`·`time`·`choice`, `shape`: 기본 보드의 누를 곳 도형 id(없으면 `""`), `kind`: `code`(코드에 있음, `src`에 `파일:줄`) / `proposal`(사용자 제안) | code는 Claude, proposal은 사용자 |
| `fxCode` | 지금 구현된 연출·입력이 열리는 시점·시간 상수(`상수=값 (파일)`) 2~5줄 | Claude |
| `fx` | `{enter, exit, timing, note}` 사용자의 연출 메모(제안) | 사용자 |
| `capture`, `captureNote` | 실제 화면 캡처 에셋 ID(32자 16진수, 보드가 `/_blob/<id>`로 배경에 깐다)와 찍은 방법·커밋 | Claude |
| `review` | `{status, at, response}` — `none` → `requested`(사용자 '반영 요청') → `applied` / `skipped`(Claude) | 둘 다 |
| `note` | 임시값·추정·연결 없음 같은 한두 줄 | Claude |
| `updatedAt`, `updatedBy` | ms, `claude` / `page` | 둘 다 |

- 기존 문서는 `if_version`으로만 고친다. Claude가 고칠 때 `kind: proposal` 연결과 `fx`·`review`(사용자 몫)는 지우지 않는다.
- 기본 보드(`board`)의 도형 형식·`label`(화면 이름 + 상수 이름) 규칙은 `board-asks.md` '3. 초안 보드'와 같다. 사용자가 고친 뒤(`updatedBy: "page"`)에는 Claude가 다시 쓰지 않는다.

## 2. 화면 목록 갱신 (사용자가 "화면 목록 갱신해 줘"라고 하거나, `main` 병합 범위에 화면 코드가 있을 때)

1. 코드(`view/intro_view.gd`의 장면 전환과 `_add_hit`, `view/**/*_view_data.gd` 상수, `core/` 상태 기계)에서 화면과 전환을 다시 읽는다. 큰 작업이면 읽기 전용 하위 에이전트에 맡긴다.
2. 새 화면은 문서와 기본 보드를 만든다. 있는 화면은 `kind: code` 연결·`fxCode`·`state`·`note`만 바꾼다. 코드에서 사라진 화면은 지우지 않고 `note`에 `코드에 없음(<날짜>)`을 적는다(사용자가 지운다).
3. 기본 보드가 `updatedBy: "claude"`이고 사용자가 손대지 않았으면 현재 값으로 다시 그린다. 사용자가 고쳤으면 그대로 두고 `note`에 `코드 값이 바뀜 — 보드와 다를 수 있음`을 적는다.
4. `main`에 병합할 때마다(ID `검증 완료`·SETUP·hotfix·rework 모두, `artifact-sync.md`가 부른다) 병합 범위에서 `view/`·`core/`·화면 데이터가 바뀐 화면만 1~3을 한다. 실패해도 멈추지 않고 보고에 적는다.

## 3. 실제 화면 캡처 (사용자가 "화면 캡처 갱신해 줘"라고 할 때, 또는 2와 같이)

- `bash tools/capture.sh res://view/intro_main.tscn --size=405x720 --at=<초> --tap=<X,Y@T;…> [--save-from=<저장 파일>]`로 그 화면에 닿는 탭 순서를 재현해 찍는다. 플레이 저장 파일은 건드리지 않는다(캡처 도구 머리말).
- 화면마다 찍은 명령은 그 화면 문서의 `captureNote`에 있다(2026-11-15 23개). 체크포인트에서 시작하는 저장 파일은 `tools/capture/saves/save_<체크포인트>.json`(`save_broken.json` = 저장 오류 화면용으로 일부러 끊긴 파일)을 `--save-from`에 넘긴다. 저장 형식이 바뀌면 이 파일들도 고친다.
- 끌기(drag) 입력은 캡처 도구에 없어 끌기 뒤 화면은 체크포인트 저장으로 시작해 찍는다.
- `Artifact` 도구 `asset: true`로 보드에 올리고, 받은 에셋 ID를 `capture`에, 찍은 방법(옵션·커밋 해시)을 `captureNote`에 적는다. 같은 화면의 옛 에셋은 새 ID를 쓴 뒤 지운다(다른 문서가 가리키지 않을 때만).
- 캡처는 판정이 아니다. 닿지 못한 화면은 `captureNote`에 이유를 적고 넘어간다.

## 4. 반영 요청 처리 (`/next` 0단계 3 반영 대기 확인에서 `screens=<id>`가 나왔을 때 — `review.status`는 중첩 필드라 조건 조회가 안 되므로 `updatedBy == page`로 좁혀 `tools/pending_scan.py`로 찾는다)

잠금을 가진 `/next`만 코드를 바꾼다. `/next spec`은 아래 '명세로 넘길 것'만 한다.

1. 화면 문서와 기본 보드, 관련 보드를 읽는다. 기본 보드를 `boards/<보드 ID>-v<n>`으로 복사해 고정본을 남긴다(`board-asks.md` 4-2와 같다).
2. 요청을 셋으로 나눈다.
   - **화면 임시값**: 보드에서 옮긴 위치·크기(도형 `label`의 상수 이름과 짝지어지는 것). `board-asks.md` '4. 반영'의 반영 경로(진행 중 ID는 implementer 단계에 흡수, `검증 완료` ID는 `rework/<id 소문자>-board-<화면 id>` '화면 수치만 바꾸는 조정')로 처리한다.
   - **명세로 넘길 것**: `kind: proposal` 연결(화면 흐름), `fx` 연출 메모, 상수로 옮길 수 없는 새 요소. **게임 규칙이므로 바로 코드에 넣지 않는다.** 그 화면 `system`의 ID별로 `requests.md`의 rework 절차(영향 분석 → 명세 재작업 → 구현)로 넘긴다. 사용자 본인의 요청이므로 `confirmed`로 본다. 명세 안의 새 규칙은 사용자 제안이므로 `(확정, 사용자 결정 <날짜> — 화면 구도 보드)`로 적되, 수치는 `임시값`이다.
   - **처리하지 않을 것**: 무엇을 원하는지 알 수 없는 메모. 추측하지 않고 `response`에 "무엇을 바꿀지 메모에 적어 주세요"를 적는다.
3. 반영한 제안 연결은 코드가 생긴 뒤 다음 화면 목록 갱신에서 `kind: code`로 바뀐다(그 전까지 제안으로 남긴다). 반영한 `fx` 항목은 `fxCode`에 들어가면 사용자 메모에서 지우지 않는다(사용자 몫).
4. 끝나면 `review`를 `{status: "applied", at, response}`로, `updatedBy`를 `"claude"`로 `update`(`if_version`). `updatedBy`를 되돌려야 다음 `/next`의 반영 대기 확인(`updatedBy == page` 조회)이 처리한 화면을 다시 읽지 않는다. `response`는 한국어 2줄 이내(바꾼 상수 수, 넘긴 명세 ID, 커밋 해시와 `다음 빌드에 들어감`, 고정본 ID). 처리하지 않을 것(메모 요청)·`skipped`도 `updatedBy: "claude"`로 쓴다. 명세로 넘기기만 했으면 `applied` 대신 `requested`로 두고 `response`에 "명세 재작업 중: <ID>"를 적은 뒤 그 ID가 `검증 완료`되면 `applied`로 바꾼다.
5. 실패하면 `requested`로 두고 `response`에 이유를 적은 뒤 오류 트래커에 기록한다.

## 5. 흐름 검증 (보드가 화면에서 보여 주는 것)

보드는 `start` 화면에서 연결(코드 + 제안)을 따라 **들어갈 길 없음**, 나가는 연결이 없는 **나가는 길 없음**, 목록에 **없는 화면**을 가리키는 연결, **보드 없음**을 표시한다. 사용자가 이것을 보고 고칠 곳을 고른다. Claude가 화면 목록을 갱신한 뒤에는 같은 검사를 데이터로 한 번 해 보고 결과를 보고에 한 줄로 적는다(멈춤 조건이 아니다).
