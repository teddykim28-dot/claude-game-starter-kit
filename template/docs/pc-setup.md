# 두 번째 PC 설정 (집 PC를 노트북과 같은 환경으로)

> 2026-11-30 SETUP, 사용자 요청("노트북이 메인, 집 PC에도 같은 환경을 두고 양쪽에서 동시에 작업"). 집 PC를 설정할 때와 PC 두 대의 동작이 헷갈릴 때만 읽는다. `(잠정)` 표시는 메인 추천안이고 작업 기록 결정 `d-20261130-setup-second-pc`로 사후 확인을 받는다.

## 1. 역할

| 기기 | 역할 | 하는 일 |
|---|---|---|
| 노트북 | **메인 PC** | 지금까지와 같다. 15분 예약(`/next auto`), 이어 달리기(`next-chain`), `control/tick`은 노트북만 쓴다 |
| 집 PC | **보조 PC** | 사람이 보는 세션만: `/next`, `/next spec`, 수동 작업, 테스트 플레이. 예약 작업은 등록하지 않는다 `(잠정)` |
| 클라우드 | 예비 | 그대로(노트북의 `tick`이 90분 넘게 없을 때만 자동 실행) |

- 예약을 한쪽에만 두는 이유: 구현은 메인 잠금 하나로 한 번에 한 곳만 하므로, 예약을 두 PC에 두면 한쪽은 15분마다 `다른 실행이 작업 중`으로 끝나며 토큰만 쓴다. 노트북이 꺼졌을 때의 대비는 클라우드 예비 실행이 이미 한다.
- CLAUDE.md와 스킬 문서의 'PC'는 두 대 모두에 해당한다. '이 PC'는 그 세션이 도는 기기다(잠금의 `pc:<컴퓨터 이름>`으로 구분).

## 2. 집 PC에서 한 번 하는 일

PowerShell에서 차례로 한다. 설치는 모두 사용자가 직접 실행하거나, 로컬 Claude 세션에 맡길 때도 사용자가 시킨 것만 한다.

1. Git(Git Bash 포함) 설치 — 훅과 `tools/*.sh`가 Git Bash로 돈다.
   ```
   winget install --id Git.Git -e
   ```
2. 새 터미널을 열고 저장소를 받는다. 처음에는 브라우저로 GitHub 로그인을 묻는다. 폴더 위치는 어디든 된다(문서에 적힌 `C:\Users\<이름>\…` 경로는 노트북의 예다).
   ```
   git clone https://github.com/__GITHUB_USER__/__PROJECT_SLUG__.git "$env:USERPROFILE\games\__PROJECT_SLUG__"
   ```
   커밋에 쓸 이름이 없으면 `git config --global user.name "<이름>"`, `git config --global user.email "<메일>"`도 한다(노트북과 같은 값).
3. Godot 4.7.2 표준판 — 노트북과 같은 winget 꾸러미라서 `tools/test.sh`가 같은 자리에서 찾는다.
   ```
   winget install --id GodotEngine.GodotEngine -e --version 4.7.2
   ```
   버전을 못 찾으면 `winget show --id GodotEngine.GodotEngine --versions`로 표기를 확인한다.
4. Python과 gdlint(`tools/lint.sh`, `tools/*.py`).
   ```
   winget install --id Python.Python.3.12 -e
   pip install "gdtoolkit==4.*"
   ```
   Windows용 Python에는 `python3` 이름이 없다(`tools/*.py`는 `python3`으로 부른다). 같은 폴더에 복사본을 둔다(2026-11-30 집 PC에서 확인).
   ```
   Copy-Item (Get-Command python).Source ((Get-Command python).Source -replace 'python\.exe$','python3.exe')
   ```
5. Claude 데스크톱 앱에 **노트북과 같은 계정**으로 로그인하고, Code 탭에서 위 폴더를 열어 로컬 세션을 시작한다. Notion 커넥터와 작업 기록 아티팩트는 계정에 붙어 있어 따로 옮길 것이 없다(첫 세션에서 Notion 도구가 보이는지만 확인).
6. 점검 — Git Bash(또는 로컬 Claude 세션)에서. PowerShell에서는 `& "C:\Program Files\Git\bin\bash.exe" tools/pc-check.sh --test`:
   ```
   bash tools/pc-check.sh --test
   ```
   `RESULT OK`가 나오면 끝이다. `MISSING` 줄에는 할 일이 같이 나온다. `WARN hostname`이 나오면 집 PC의 컴퓨터 이름이 노트북과 같은 것이니 Windows 설정에서 이름을 바꾼다(같으면 서로의 잠금을 자기 것으로 보고 넘겨받는다).

하지 않는 것:
- 예약 작업(`scheduled-task`, `next-chain`)을 집 PC의 Claude 앱에 등록하지 않는다 `(잠정)`.
- 내보내기 템플릿은 선택이다. 없으면 exe 빌드를 건너뛴다(`build.md`의 `NO-TEMPLATE`). 설치는 사용자 승인 뒤에만.
- `.godot/` 캐시, `build/`, `.claude/next.*`, 플레이 저장 파일은 PC마다 따로다. 옮기지 않는다.

## 3. 양쪽에서 동시에 작업할 때

두 PC는 `origin`을 거쳐서만 작업을 주고받는다. 잠금(원격 브랜치 `next-lock`)이 기기 이름으로 구분되므로 규칙은 지금과 같다.

| 한쪽이 하는 일 | 그동안 다른 쪽이 할 수 있는 일 |
|---|---|
| 구현(`/next` — 메인 잠금) | `/next spec`(다른 ID 명세), Notion·작업 기록·아티팩트 작업, 읽기, 자기 폴더에서 테스트·테스트 플레이 |
| 구현(메인 잠금) | 다른 코드 작업은 **자기 작업 브랜치에서만** 하고 push까지만 한다. `main` 병합은 잠금이 풀린 뒤(잠금을 잡고) 한다 `(잠정 — operations.md '별도 작업 트리' 방식을 다른 PC의 폴더에 그대로 적용)` |
| 명세(`/next spec` — ID 점유) | 다른 ID의 명세, 또는 구현 |

- **구현 `/next` 두 개를 동시에 돌리는 것은 지금 규칙으로는 안 된다**(메인 잠금이 하나, `main`은 fast-forward만). 이것을 풀려면 잠금 방식을 바꾸는 별도 SETUP 결정이 필요하다.
- 작업을 시작할 때 받고(`git fetch origin --prune`, `main`은 `--ff-only`), 커밋하면 올린다. push하지 않은 작업은 다른 PC가 볼 수 없다. 자리를 옮기기 전에 push한다.
- 다른 PC가 잡은 메인 잠금은 마지막 갱신 뒤 **180분**이 지나야 넘겨받는다(클라우드가 PC 잠금을 볼 때와 같다, `tools/next-lock.sh`). 넘겨받으면 작업 기록 `errors`에 `pc-takeover`를 남긴다(`lock.md`).
- `next.manual`(최근에 직접 입력했으면 예약 자동 실행이 비켜 주는 규칙)은 기기마다 따로다. 집 PC에서 입력해도 노트북의 자동 실행은 멈추지 않는다 — 양쪽 동시 작업이 목적이므로 그대로 둔다. 노트북의 자동을 멈추려면 어느 기기에서든 `#수동`(공용 `control/auto`)을 쓴다. `#수동지금`은 그 PC에서 도는 세션만 바로 멈출 수 있다.
- 집 PC에서 작업을 마친 세션은 이어 달리기를 열지 않는다(`next-chain`이 없다, `chain.md`). 노트북의 15분 예약이 잇는다.
- 검증 태그 만들기·병합된 원격 브랜치 지우기(`flush-tags` 등 PC 전용 작업)는 두 PC 어디서든 된다.
