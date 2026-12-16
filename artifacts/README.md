# 아티팩트 4개 — 원본 HTML과 게시 방법

원래 개발자의 claude.ai 아티팩트에서 받은 HTML이다(2026-12-10 기준. 작업 기록·도감·테스트 리포트 추적은 최신, 화면 구도 보드·스테이지 편집기는 2026-11-23 판 — 그 뒤로 바뀌지 않았다). 화면 시안 모음은 게임마다 내용이 달라 원본을 넣지 않았다 — 규칙은 `template/.claude/skills/next/artifacts.md` '화면 시안'. 친구의 Claude가 **새 아티팩트로 게시**한다. 안에 쌓인 데이터(기록·보드·도감 사본·표)는 옮기지 않으므로 빈 상태로 시작한다.

## 게시 순서 (친구의 Claude가 할 일)

1. `artifact-capabilities` 스킬과 `artifact-design` 스킬을 먼저 불러온다(Artifact 도구 설명이 요구함).
2. 파일 안의 자리표시(`__GAME_NAME__`, `__NOTION_PROGRESS_VIEW_URL__`, `__SCREEN_BOARD_URL__`)를 채운다. `__SCREEN_BOARD_URL__`은 보드를 한 번 게시해 URL을 받은 뒤 채우고 다시 게시한다.
3. 아래 표의 `capabilities`를 그대로 주어 게시하고, **첫 게시에 `pin: true`** 로 고정한다.
4. 받은 URL을 `SETUP-GUIDE.md` 자리표시 표(`__WORK_LOG_URL__` 등)에 적고 템플릿 문서들에 채운다.

| 파일 | 아티팩트 이름 | capabilities (게시할 때 그대로) | 쓰는 컬렉션 |
|---|---|---|---|
| `work-log.html` | 개발 작업 기록 | `{"db":{"rules":[{"path":"requests","read":"view","write":"owner"},{"path":"control","read":"view","write":"owner"}]},"mcp":{"servers":[{"server":"Notion","tools":["notion-query-data-sources"]}]},"user":{}}` | `decisions`, `errors`, `requests`, `control` |
| `screen-board.html` | 화면 구도 보드 | `{"assets":{},"db":{"rules":[{"path":"","write":"owner"}]},"downloads":{}}` | `boards`, `specs`, `asks`, `screens` |
| `codex.html` | 도감(수치표) | `{"db":{"rules":[{"path":"meta","read":"view","write":"admin"},{"path":"proposals","read":"view","write":"interact"}]},"user":{}}` | `meta`(`meta/balance` 수치표 사본), `proposals` |
| `report-tracker.html` | 테스트 리포트 추적 | `{"assets":{},"db":{"rules":[{"path":"","read":"view","write":"owner"}]},"sample":{"images":true},"user":{}}` | `reports`, `builds` (사진은 assets) |
| `stage-editor.html` | 스테이지 편집기 | `{"db":{"rules":[{"path":"ref","write":"admin"}]}}` | `tables`, `ref` |

- capabilities 이름이나 규칙 형식이 그 사이 바뀌었으면 `artifact-capabilities` 스킬의 현재 형식에 맞춘다.
- 작업 기록은 Notion 커넥터(이름 `Notion`)로 '진행 중' 보기를 읽는다. 친구 계정에 Notion 커넥터가 연결돼 있어야 '다음 할 일' 탭이 보인다.

## 그대로 써도 되는 것과 고쳐야 하는 것

| 아티팩트 | 그대로 | 친구 게임에 맞게 고칠 것 |
|---|---|---|
| 개발 작업 기록 | 거의 전부(사후 확인·결정·오류·요청·자동 운전 탭) | 머리 문구의 게임 이름, 입력 예시(placeholder)의 ID |
| 화면 구도 보드 | 도형 그리기·보드·그림 요청·화면 목록 | 캔버스 크기 `W = 720, H = 1280`(세로 모바일 기준). 친구 게임 해상도가 다르면 바꾼다 |
| 도감(수치표) | 저장소 `data/*.gd` 상수 → `tools/balance/balance.py dump` → 표로 보기 → 칸에서 고쳐 '반영 요청' → `/next`가 `balance.py apply`로 같은 자리에 반영하는 흐름 | `balance.py` 안의 표 정의(`BtlData.MONSTERS` 같은 경로·열 이름)는 원래 게임 것이다. **친구 게임의 `data/` 상수가 생긴 뒤** 그 경로로 표 정의를 다시 쓴다. 아이템·용병 카드용 `tools/catalog/build.py`는 쓰지 않는다 |
| 스테이지 편집기 | 편집 → `draft` 저장 → '반영 요청'(`apply`) → `/next`가 저장소 JSON에 반영하는 흐름 | 스테이지·웨이브·몬스터·배경 구조가 무기 공방 전용. **친구 게임에 스테이지 표가 생긴 뒤** 다시 만든다 |

테스트 리포트 추적은 첫 APK를 폰에서 해 볼 때(7단계 이후) 게시하고, 그때 `scheduled-tasks/bug-report-worker`를 함께 등록한다. 도감과 스테이지 편집기는 게임 데이터가 없으면 빈 화면만 보인다. 첫날에는 **작업 기록과 화면 구도 보드만** 게시하고, 도감·편집기는 데이터 표 명세가 `검증 완료`된 뒤 만드는 것을 추천한다.
