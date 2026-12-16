# 게임 개발 환경 시작 지침 (Claude가 읽고 진행하는 문서)

> **이 문서를 읽는 Claude에게.** 이 폴더(`starter-kit/`)는 다른 사람이 실제로 쓰고 있는 "Claude + GitHub + Notion + Godot" 게임 개발 환경을 옮겨 온 것이다. 지금 대화하는 사람(이하 **사용자**)은 Claude를 처음 써 보고, **자기 게임**을 만들려고 한다. 아래 단계를 순서대로 진행해 같은 환경을 사용자의 PC·계정에 만들어라.
>
> - 단계마다 무엇을 왜 하는지 한두 문장으로 쉽게 설명하고 진행한다. 사용자에게 쓰는 글은 모두 한국어로 쓴다.
> - **🙋 표시는 사람이 직접 해야 하는 일이다** (가입, 로그인, 비밀번호, 인증 코드, 권한 승인, 결제). 화면에서 어디를 누르는지 안내하고, 끝났다고 말할 때까지 기다린다. 비밀번호·인증 코드를 대신 입력하거나 물어보지 않는다.
> - 설치 명령은 실행 전에 무엇을 설치하는지 말하고 승인을 받는다. 화면 메뉴 이름은 앱 버전마다 다를 수 있으니, 막히면 사용자에게 스크린샷이나 보이는 글자를 물어 맞춘다.
> - 끝난 단계는 맨 아래 **진행 체크리스트**에 표시해 가며 진행한다(이 파일을 직접 고쳐도 된다). 세션이 끊겨도 체크리스트를 보고 이어 간다.

## 이 환경이 하는 일 (사용자에게 먼저 설명할 내용)

> 연결 지도와 '중간 과정이 보이는 자리' 표는 `ENVIRONMENT.md`에 있다. 1단계 전에 그 문서로 전체 모습을 먼저 보여 준다.

1. **Notion** — 게임 기획과 "시스템 명세"를 적는 곳. 기능 하나(예: 화면 이동, 저장)마다 ID(`FLOW-01`, `SAVE-01`)를 붙이고 명세 한 장을 쓴다. 상태가 `초안 → 명세 검토 → 구현 준비 → 구현 중 → 코드 리뷰 → 검증 완료`로 넘어간다.
2. **GitHub** — 게임 코드 저장소. 명세 ID 단위로 브랜치·커밋하고, 클라우드·휴대폰에서도 같은 코드를 이어 작업한다.
3. **Godot 4.7.2 (GDScript)** — 게임 엔진. 첫 버전은 그림·소리 없이 도형과 글자로 규칙부터 확인한다.
4. **Claude Code** — `/next` 한 번이면 Claude가 Notion 상태를 읽고 다음 할 일(명세 쓰기 → 검토 → 구현 → 코드 리뷰 → 테스트 → 기록)을 알아서 이어 간다. 결정이 필요하면 추천안으로 먼저 진행하고, 사용자는 나중에 휴대폰에서 승인하거나 되돌린다.
5. **claude.ai 아티팩트 4개** — 휴대폰으로 보는 화면: 개발 작업 기록(사후 확인·요청), 화면 구도 보드(화면 배치 그리기), 도감(데이터 값 제안), 스테이지 편집기(스테이지 표 고치기).

## 폴더 구성

| 경로 | 내용 |
|---|---|
| `SETUP-GUIDE.md` | 이 문서 |
| `ENVIRONMENT.md` | 연결 지도, 진행 과정이 보이는 자리, 하루 흐름 |
| `scheduled-tasks/` | 예약 작업 3개(15분 `/next`, 이어 달리기, 버그 리포트 건별 처리)의 지침 원본 |
| `explainer/index.html` | 친구에게 보여 주는 환경 소개 페이지(아티팩트로 게시해 볼 수 있다) |
| `README.md` | 사용자(사람)용 짧은 안내와 Claude 사용법 |
| `notion-structure.md` | Notion에 만들 페이지·데이터베이스 구조 |
| `artifacts/` | 아티팩트 4개의 HTML 원본과 게시 방법(`artifacts/README.md`) |
| `template/` | 새 게임 저장소에 복사할 파일: `CLAUDE.md`, `.claude/`(하위 에이전트 4개, `/next` 스킬, 훅, 설정), `tools/`, `tests/run_tests.gd`, `.github/workflows/`, `docs/` |

`template/`의 문서들은 원래 개발자가 지금(2026-12-06 기준) 게임을 만들며 쓰는 규칙 문서다(첫 게임 '무기 공방'부터 다듬어 온 것). 규칙(절차)은 그대로 쓰고, 게임 고유 내용과 자리표시(`__이름__`)만 사용자 게임에 맞게 바꾼다.

---

## 1단계 — 계정과 앱 준비 🙋

사용자에게 아래를 확인한다. 없는 것만 안내한다.

- [ ] 🙋 claude.ai 유료 플랜(Pro 또는 Max) — Claude Code와 클라우드 세션에 필요. 사용량이 많은 작업이라 Max를 권하되 결정은 사용자에게 맡긴다.
- [ ] 🙋 Claude 데스크톱 앱(Windows) 설치·로그인 — 지금 이 대화가 데스크톱 앱 Code 탭이면 끝난 것.
- [ ] 🙋 휴대폰 Claude 앱 설치·같은 계정 로그인.
- [ ] 🙋 GitHub 계정 (github.com 가입).
- [ ] 🙋 Notion 계정 (notion.com 가입, 개인 워크스페이스면 충분).

## 2단계 — PC 도구 설치

Windows 기준. 각 명령을 실행하기 전에 승인을 받는다. 이미 있으면 건너뛴다(`--version`으로 확인).

| 도구 | 용도 | 설치 (PowerShell) | 확인 |
|---|---|---|---|
| Git for Windows | 버전 관리 + **Git Bash**(훅·도구 스크립트가 bash로 돈다) | `winget install --id Git.Git -e` | `git --version` |
| GitHub CLI | 저장소 만들기·로그인 | `winget install --id GitHub.cli -e` | `gh --version` |
| Godot 4.7.2 | 게임 엔진 | `winget install --id GodotEngine.GodotEngine -e --version 4.7.2` (버전 지정이 안 되면 godotengine.org에서 4.7.2 표준판을 받는다) | 콘솔 실행 파일 `Godot_v4.7.2-stable_win64_console.exe` 경로를 찾아 기록 → `__GODOT_CONSOLE_EXE__` |
| Python 3 | 도구 스크립트(`tools/*.py`), 문법 검사 | `winget install --id Python.Python.3.12 -e` | `python --version` |
| gdtoolkit | GDScript 문법 검사(`tools/lint.sh`) | `pip install "gdtoolkit==4.*"` | `gdlint --version` |

설치 뒤 새 터미널을 열어야 PATH가 잡힌다고 알려 준다.

## 3단계 — GitHub 연결

1. 🙋 `gh auth login` — 사용자가 직접 실행한다(GitHub.com → HTTPS → 브라우저 로그인, 화면의 코드를 브라우저에 입력). Claude는 명령만 알려 준다.
2. `git config --global user.name` / `user.email` — 값은 사용자에게 물어 넣는다(GitHub에 보이는 이름·메일).
3. 게임 이름과 저장소 이름(영문 소문자·하이픈, 예 `paper-knight`)을 사용자와 정한다 → `__PROJECT_SLUG__`.
4. 비공개 저장소를 만든다: `gh repo create <slug> --private` — **외부에 만드는 작업이라 실행 전에 한 번 더 확인**한다.

## 4단계 — Notion 연결과 구조 만들기

1. 🙋 claude.ai → 설정 → 커넥터(Connectors)에서 **Notion**을 추가하고 Notion 화면에서 워크스페이스 접근을 허용한다. 커넥터 이름이 `Notion`이어야 작업 기록 아티팩트가 읽을 수 있다.
2. 이 세션에서 Notion 도구(`notion-search` 등)가 보이는지 확인한다. 안 보이면 데스크톱 앱을 다시 시작하거나 세션 커넥터 설정에서 켜 달라고 한다.
3. 사용자에게 게임 한 줄 소개를 듣고, `notion-structure.md`대로 페이지와 데이터베이스를 만든다(최상위 페이지 → Documents DB → 컨셉·게임 흐름·아이디어 원본·구현 명세·개발 작업 기록 페이지 → 구현 명세 안에 시스템 명세 DB → `진행 중` 보기).
4. 만든 URL과 ID를 5단계 자리표시 표에 적는다. data source ID는 DB를 `notion-fetch`하면 나오는 `collection://…` 값이다.

게임 내용(게임 흐름의 플레이 순서, 첫 ID 목록)은 **이 단계에서 지어내지 않는다.** 빈 뼈대만 만들고 8단계에서 사용자와 대화로 채운다.

## 5단계 — 게임 저장소 만들기

1. 작업 폴더 위치를 사용자에게 묻는다(예 `D:\games\<slug>`) → `__PROJECT_DIR__`. Git Bash 경로(`/d/games/<slug>`)는 `__PROJECT_DIR_BASH__`.
2. 3단계 저장소를 그 폴더에 clone한다.
3. `template/`의 내용(숨김 폴더 `.claude`, `.github` 포함)을 그대로 저장소 루트에 복사한다.
4. 아래 자리표시를 모두 채운다. 채운 뒤 `grep -rn "__[A-Z_]*__" .`로 남은 것이 없는지 확인한다(아티팩트 URL은 6단계 뒤에 채우므로 그때 다시 확인).

| 자리표시 | 넣을 값 | 얻는 곳 |
|---|---|---|
| `__GAME_NAME__` | 게임 이름(가제) | 사용자 |
| `__GAME_ONE_LINER__` | 게임 한 줄 소개(`CLAUDE.md` 맨 위) | 사용자 |
| `__GAME_SHORT__` | 짧은 별칭(예약 작업 이름에 붙음) | 사용자 |
| `__PROJECT_SLUG__` | 저장소 이름 | 3단계 |
| `__GITHUB_USER__` | GitHub 사용자 이름(`docs/pc-setup.md`의 clone 주소) | 3단계 |
| `__PROJECT_DIR__` / `__PROJECT_DIR_BASH__` | 작업 폴더 경로 | 5단계 1 |
| `__GODOT_CONSOLE_EXE__` | Godot 콘솔 실행 파일 전체 경로 | 2단계 |
| `__EXE_NAME__` / `__ANDROID_PACKAGE__` | 빌드 파일 이름(영문), 안드로이드 패키지명(예 `kr.<이름>.prototype`) | 사용자와 정함 |
| `__NOTION_GAME_FLOW_URL__` · `__NOTION_CONCEPT_URL__` · `__NOTION_IDEA_URL__` · `__NOTION_IMPL_SPEC_URL__` | 각 페이지 URL | 4단계 |
| `__NOTION_SPEC_DB_URL__` / `__NOTION_PROGRESS_VIEW_URL__` | 시스템 명세 DB URL / `진행 중` 보기 URL | 4단계 |
| `__SPEC_DATA_SOURCE_ID__` / `__DOCS_DATA_SOURCE_ID__` | 시스템 명세 / Documents의 data source ID (`collection://` 뒤) | 4단계 |
| `__CLOUD_TRIGGER_ID__` | 클라우드 예비 실행 루틴 ID(`operations.md`). 9단계에서 만들 때 채우고, 안 만들면 그 문단에 '쓰지 않음'이라고 적는다 | 9단계(선택) |
| `__REPORT_TRACKER_URL__` / `__REPORT_TRACKER_SLUG__` | 테스트 리포트 추적 아티팩트 URL / slug | 6단계(첫 APK 뒤) |
| `__MOCKUP_GALLERY_URL__` | 화면 시안 모음 아티팩트 URL(첫 시안을 만들 때) | 나중에 |
| `__WORK_LOG_URL__` · `__SCREEN_BOARD_URL__` · `__CODEX_URL__` · `__STAGE_EDITOR_URL__` | 아티팩트 URL | 6단계 |

5. `CLAUDE.md`를 사용자 게임에 맞게 고친다.
   - 맨 위 제목·한 줄 설명을 사용자 게임으로 바꾼다.
   - **절대 규칙, 에이전트 파이프라인, Git 규칙은 그대로 둔다** — 이 환경의 핵심이다.
   - 날짜가 붙은 "(사용자 지시, 2026-11-xx)" 같은 이력은 원래 개발자의 것이다. 규칙 문장은 남기고 괄호 속 이력은 지워도 된다.
   - 예시 ID(`FLOW-01` 등)는 그대로 둬도 된다(형식 예시).
   - '기술 기준'의 **PC = 노트북(메인) / 집 PC(보조)** 문단은 원래 개발자의 기기 구성이다. 사용자에게 개발용 PC가 몇 대인지 물어 맞춘다. 한 대면 '이 저장소가 있는 Windows PC 한 대'로 줄이고 `docs/pc-setup.md`와 `tools/pc-check.sh`는 두 번째 PC가 생길 때 쓴다고 적어 둔다.
6. Godot 프로젝트를 새로 만든다(에디터를 열지 말고 파일로):
   - `project.godot` — 이름, 세로 화면(예 720×1280, `window/handheld/orientation`), 그리고 **`gdscript/warnings/untyped_declaration=2`**(타입 없는 선언을 오류로).
   - 폴더 `core/`(규칙 코어, Node 금지), `view/`(도형 화면), `data/`(임시값), `tests/`.
   - `tests/run_tests.gd`는 그대로 쓴다(테스트 찾기·실패 시 종료 코드 1·`--only`/`--verbose`). 혹시 원래 게임 전용 `preload`가 보이면 그 줄만 지운다.
   - `tools/capture/saves/`의 저장 파일들은 원래 게임의 화면 캡처용 예시다. 캡처 도구를 쓸 때 사용자 게임의 저장 형식으로 새로 만들고 예시는 지운다.
   - 견본 테스트 하나(`tests/setup/test_setup.gd`, `test_SETUP_runner_works`)를 만들어 `bash tools/test.sh`가 통과하는지 확인한다.
7. 게임 전용 문서 정리:
   - `.claude/skills/next/board-catalog.md`, `stage-editor.md`, `artifact-sync.md`와 `artifacts.md`의 도감·스테이지 편집기 부분은 원래 게임의 데이터(아이템·용병·몬스터·스테이지)를 전제로 한다. 사용자 게임에 그 데이터 표가 생기기 전까지는 각 문서 맨 위에 `> 아직 이 게임에 없음 — 데이터 표 명세가 검증 완료되면 맞춘다`를 적어 둔다.
   - `tools/catalog/build.py`(도감 사본 생성기)도 같은 이유로 나중에 다시 쓴다.
   - `.github/workflows/android-apk.yml`(휴대폰 테스트용 APK 자동 빌드)은 키 저장소 비밀값(`ANDROID_DEBUG_KEYSTORE_B64`)이 필요하다. 첫날에는 파일만 두고, 안드로이드 빌드가 필요해질 때 `docs/dev-tools.md`를 보며 사용자와 설정한다.
8. `bash tools/lint.sh`, `bash tools/test.sh`가 통과하면 첫 커밋(`SETUP: 개발 환경 초기 구성`)하고 push한다. 이 저장소의 Git 규칙(작업 단위 브랜치 → `main` fast-forward)은 이 커밋부터 적용한다.

## 6단계 — 아티팩트 게시

`artifacts/README.md`를 읽고 따른다. 요약:

1. `artifact-capabilities`, `artifact-design` 스킬을 먼저 불러온다.
2. **작업 기록**과 **화면 구도 보드**를 게시한다(capabilities 그대로, 첫 게시에 `pin: true`). 보드는 URL을 받은 뒤 HTML 안 `__SCREEN_BOARD_URL__`을 채워 다시 게시한다.
3. 도감과 스테이지 편집기는 데이터 표가 생긴 뒤 만든다고 사용자에게 설명한다(원하면 지금 빈 상태로 게시해도 된다).
4. 받은 URL을 저장소 문서의 자리표시에 채우고 커밋한다.
5. 사용자에게 휴대폰 Claude 앱에서 작업 기록을 열어 보게 한다(사이드바 고정 확인).

## 7단계 — 클라우드와 휴대폰 개발

1. 🙋 claude.ai/code(웹)에 들어가 GitHub를 연결한다 — Claude GitHub 앱 설치 화면에서 이 저장소 접근을 허용한다.
2. 🙋 클라우드 환경을 하나 만들고, **설정 스크립트(Setup script)** 칸에 저장소의 `tools/cloud/setup.sh` 내용을 그대로 붙여 넣는다(Godot 4.7.2와 gdlint를 설치한다. 5분 안에 끝나면 캐시된다).
3. 클라우드 세션을 하나 열어 `bash tools/test.sh`가 통과하는지 확인한다(클라우드는 bash·Ubuntu라 PowerShell 명령을 쓰지 않는다 — `CLAUDE.md` '클라우드 세션' 참고).
4. 🙋 휴대폰 Claude 앱의 Code에서 같은 저장소로 세션을 열 수 있는지 확인한다. 휴대폰에서는 주로 ① 작업 기록 아티팩트로 사후 확인·요청 남기기, ② 클라우드 세션에서 `/next spec`으로 명세 쓰기를 한다. 구현·빌드는 PC가 맡는다.
5. (선택) 데스크톱 앱 설정의 원격 제어(Remote Control)를 켜면 PC에서 도는 세션을 휴대폰에서 이어 볼 수 있다.

## 8단계 — 첫 기획과 첫 명세 (사용자와 함께)

1. 사용자와 대화로 게임 컨셉과 **첫 버전 범위**(아트 없이 도형·글자로 확인할 한 판)를 정해 Notion `게임 컨셉`·`게임 흐름`에 적는다. 각 규칙에 `(확정)/(잠정)/(제안)/(미결)`을 붙인다. 사용자가 말하지 않은 규칙을 확정으로 적지 않는다.
2. 첫 시스템 ID 3~5개를 함께 고른다(보통 `FLOW-01` 화면 흐름, 핵심 조작 하나, `SAVE-01` 저장). `구현 명세` 페이지 색인과 시스템 명세 DB에 `초안`으로 넣는다.
3. `/next spec FLOW-01`을 실행해 명세 → 검토 → 잠정 채택 → `구현 준비`까지 가는 것을 사용자에게 보여 준다.
4. `/next`로 첫 구현을 돌려 `검증 완료`와 `verified/…` 태그까지 가는 것을 보여 준다.
5. 작업 기록 아티팩트의 '사후 확인' 탭에서 승인·되돌림 하는 법을 휴대폰으로 같이 해 본다.

## 9단계 — 자동 실행 (익숙해진 뒤, 선택)

> 예약 작업 지침 원본 3개가 `scheduled-tasks/`에 있다. 등록 방법은 `scheduled-tasks/README.md`.

원래 환경은 PC가 켜져 있으면 15분마다 `/next`를 예약 실행하고, 사용자가 PC에 입력하는 동안은 비켜 준다(`.claude/hooks/`, `.claude/skills/next/auto-toggle.md`, `chain.md`). 처음 1~2주는 **수동 `/next`만** 쓰고, 흐름에 익숙해지면 사용자와 상의해 예약 작업을 만든다. 예약은 사용량을 많이 쓴다는 점을 먼저 알린다.

---

## 진행 체크리스트

- [ ] 1 계정·앱 (Claude 유료, 데스크톱 앱, 휴대폰 앱, GitHub, Notion)
- [ ] 2 Git · GitHub CLI · Godot 4.7.2 · Python · gdtoolkit 설치
- [ ] 3 `gh auth login`, git 사용자 정보, 비공개 저장소 생성
- [ ] 4 Notion 커넥터 연결, 페이지·DB·`진행 중` 보기 생성
- [ ] 5 템플릿 복사, 자리표시 채움, CLAUDE.md 고침, Godot 프로젝트, 테스트·문법 검사 통과, 첫 커밋·push
- [ ] 6 작업 기록·화면 구도 보드 게시·고정, URL 반영 커밋
- [ ] 7 claude.ai/code GitHub 연결, 클라우드 환경(설정 스크립트), 클라우드 테스트 통과, 휴대폰 확인
- [ ] 8 첫 기획, 첫 ID, `/next spec` → `/next` 한 바퀴
- [ ] 9 (선택) 자동 실행

### 채운 값 기록 (비밀값은 적지 않는다)

| 항목 | 값 |
|---|---|
| 게임 이름 | |
| 저장소 | |
| 작업 폴더 | |
| Godot 콘솔 exe | |
| Notion 게임 흐름 | |
| Notion 시스템 명세 DB / 진행 중 보기 | |
| 작업 기록 아티팩트 | |
| 화면 구도 보드 아티팩트 | |
