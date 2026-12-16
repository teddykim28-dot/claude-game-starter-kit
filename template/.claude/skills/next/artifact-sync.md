> 아래 표의 1·4·5행(스테이지 편집기·도감 카드)은 아직 이 게임에 없음 — 데이터 표 명세가 검증 완료되면 맞춘다. **지금 쓰는 것은 2행(화면 구도 보드)과 3행(도감 수치표)** 이다. 3행은 `tools/balance/`(표 정의·페이지 원본)가 바뀌었을 때도 한다.

# 병합 뒤 아티팩트 맞추기 (`main`에 병합한 직후에만 읽는다)

사용자 지시(2026-11-16, 채팅, 요청 `r-20261116-setup-artifact-sync-on-merge`): 코드가 `main`에 병합될 때마다 아티팩트 사본을 저장소와 맞춘다. 전에는 화면 목록이 '화면을 바꾸는 ID가 검증 완료될 때'만 갱신돼 SETUP·핫픽스·재작업 커밋이 어느 아티팩트에도 들어가지 않았다.

**언제**: 잠금을 가진 `/next`가 `main`에 병합한 직후(ID `검증 완료`·SETUP·hotfix·rework·편집기/도감 반영 모두). 병합 범위는 `git diff --name-only <병합 전 main>..<병합 후 main>`.

| 바뀐 경로 | 할 일 | 규칙 |
|---|---|---|
| `data/stage/`·`data/flow_02/`·`data/monster/`(monsters·monster_stats·drop_tables)·`data/item/`·배경 표 | 스테이지 편집기 `ref/catalog`·`tables/*` 기준 표 갱신 | `stage-editor.md` 3 |
| `view/`·`core/`·화면 데이터(`*_view_data.gd`, `data/` 화면 값) | 화면 구도 보드 화면 목록 갱신 — 그 범위의 화면만 | `board-screens.md` 2 |
| `data/*.gd`(수치표에 보이는 상수) | 도감 `meta/balance` 사본 갱신(`balance.py dump` → `set`) | `board-catalog.md` 4 |
| 도감 원본(`data/item/`·`data/merc/`·`data/monster/`·`data/party/roles.json`·`data/rarity/`·`data/enhance/`·`data/craft/`·`data/tear/`·`data/visual/` 무기·동작·앵커·몬스터 외형) | 도감 보드 사본 갱신 | `board-catalog.md` 2 |
| 편집기 검사 규칙(`Stage01Catalog`·실제 데이터 검사) | 편집기 페이지 재게시 필요 | `stage-editor.md` 3-3 |

- 해당하는 줄만 하고, 해당 규칙 문서는 그때만 읽는다. 아무 줄에도 안 걸리면 읽은 것은 이 문서뿐이다.
- 각 갱신은 실패해도 멈추지 않는다. 보고에 `아티팩트: <갱신한 것 | 없음 | 실패: 이유>` 한 줄.
- 같은 실행에서 병합이 여러 번이면 마지막 병합 뒤 한 번에 해도 된다(범위는 첫 병합 전 `main`부터).
