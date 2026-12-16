# 예약 작업 3개 (원래 개발자의 노트북에서 도는 것)

Claude 데스크톱 앱의 예약 작업(scheduled tasks)으로 등록한다. 각 폴더의 `SKILL.md`가 그 작업의 지침 원본이다. 친구의 Claude는 자리표시(`__PROJECT_DIR__`, `__GAME_NAME__`, `__REPORT_TRACKER_SLUG__` 등)를 채운 뒤 예약 작업 도구(`create_scheduled_task`)로 같은 이름·일정으로 만든다. **처음 1~2주는 등록하지 않고 수동 `/next`만 쓴다**(SETUP-GUIDE 9단계). 예약은 사용량을 많이 쓴다.

| 폴더 | 이름 | 일정 | 하는 일 |
|---|---|---|---|
| `scheduled-task/` | `__GAME_SHORT__ 예약 작업` | 15분마다 `*/15 * * * *` | `/next auto` — 사람이 PC에 입력하는 동안은 비켜 주고, 아니면 다음 단계를 한 구간 진행 |
| `next-chain/` | `__GAME_SHORT__ 이어 달리기` | 없음(실행 요청으로만) | `/next auto chain` — 쉬지 않고 ID를 이어 처리(`#자동` 키워드가 시작시킴) |
| `bug-report-worker/` | `__GAME_SHORT__ 버그 리포트 건별 처리` | 매시 7·37분 `7,37 * * * *` | 테스트 리포트 추적 페이지에서 접수된 리포트 **한 건**을 잠금을 잡고 분류·핫픽스한 뒤 단계와 빌드 반영을 갱신하고 세션을 보관 |

- 세 작업 모두 같은 저장소 잠금(`tools/next-lock.sh`)을 쓰므로 동시에 돌아도 한 번에 하나만 저장소를 바꾼다. 잠금이 바쁘면 그 회차는 넘긴다.
- `bug-report-worker`는 테스트 리포트 추적 아티팩트(`artifacts/report-tracker.html`)를 게시한 뒤에 등록한다. 지침 안의 '분류' 단계는 `CLAUDE.md`의 '사용자 기능 요청의 크기별 처리'와 `.claude/skills/next/requests.md`를 따른다.
- APK는 예약 작업이 만들지 않는다. 사용자가 GitHub Actions 'Android APK'를 실행하면 다음 회차가 릴리스를 읽어 리포트를 `built`로 바꾼다.
