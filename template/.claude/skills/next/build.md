# 테스트 플레이 빌드 (PC) — SKILL.md 5절에서 옮김(2026-11-14 토큰 절약, 내용 변경 없음)

`main`에 병합한 직후, `main`에서 만든다. 빌드 실패는 멈춤 조건이 아니다(보고와 오류 트래커에만 남기고 끝낸다). **클라우드에서는 만들지 않는다**(Windows 내보내기 불가). 보고의 테스트 플레이 줄에 `클라우드 — PC에서 play.cmd로 실행`이라고 적는다.

0. **빌드 직전 도감 수치표 점검** (사용자 지시 2026-11-25 — 빌드할 때마다 마지막으로 도감에서 바뀐 수치가 없는지 보고 반영한 뒤 빌드): 도감(__CODEX_URL__) `proposals`를 `query` `status == requested`로 읽는다. `kind == "balance"`가 있으면 `board-catalog.md` '4. 수치표' 처리대로 반영·병합하고 `main`에서 다시 이 절차를 시작한다. 반영이 실패하면 그 요청은 `requested`로 두고 빌드는 그대로 한다(보고에 한 줄). 도감을 읽지 못해도 빌드는 한다. 끝나면 `python3 tools/balance/balance.py dump`로 `meta/balance`를 맞춘다(빌드한 커밋과 도감 사본 커밋이 같아야 한다).
1. 전체 테스트를 다시 실행한다(CLAUDE.md의 명령). 실패하면 빌드하지 않는다.
2. 내보내기 템플릿이 있는지 확인한다: `$env:APPDATA\Godot\export_templates\4.7.2.stable\windows_release_x86_64.exe`. 없으면 빌드하지 않고 보고에 "템플릿 없음 — `play.cmd`로 실행 가능"이라고 적는다. 템플릿은 사용자 승인 없이 내려받지 않는다.
3. 폴더 이름 `<YYYYMMDD-HHmm>-<짧은 커밋>`으로 내보낸다:
   `& "<console exe>" --headless --path __PROJECT_DIR__ --export-release "Windows Desktop" "__PROJECT_DIR__\build\<폴더>\__EXE_NAME__.exe"`
4. 종료 코드가 0이고 exe가 생겼는지 확인한다. 실행 확인은 `& "<console exe>" --headless --path __PROJECT_DIR__ --quit-after 120`으로 시작 화면이 오류 없이 뜨는지만 본다(창을 띄우지 않는다).
5. `build/`에는 최근 빌드 5개만 남기고 오래된 것은 지운다.

**빌드 맞추기** (사용자 지시 2026-11-17): 빌드는 `검증 완료`·남은 ID 없음 때만 만들면, 그 사이 `main`에 들어간 아티팩트 반영(스테이지 편집기·화면 구도 보드·도감)·핫픽스·클라우드 병합이 빌드에 늦게 들어간다. 그래서 PC의 `/next`는 끝낼 때 `bash tools/build-behind.sh`로 최근 빌드가 `main`보다 뒤처졌는지 본다.
- `BEHIND <빌드 커밋|none>..<main 커밋>`: 최근 빌드 뒤 `main`에서 게임에 들어가는 파일(`core/`·`view/`·`data/`·`assets/`·`project.godot`·`*.tscn` 등 — 스크립트의 목록)이 바뀌었다. 위 1~5대로 빌드한다. 다른 브랜치에 있으면 작업 브랜치를 push해 두고 `main`으로 바꿔 빌드한 뒤 돌아온다(잠금을 가진 동안만).
- 0의 수치표 점검은 `build-behind.sh`보다 **먼저** 한다(반영이 있으면 `main`이 바뀌어 `BEHIND`가 된다). `UP-TO-DATE`·`NO-TEMPLATE`이어도 점검은 한다.
- `UP-TO-DATE`: 최근 빌드에 `main`의 게임 파일이 모두 들어 있다(문서·도구·테스트만 바뀐 것 포함).
- `NO-TEMPLATE`: 내보내기 템플릿이 없다. 빌드하지 않는다. `play.cmd`는 현재 코드로 실행되므로 `main`을 받으면 반영이 바로 보인다.


**안드로이드 APK — GitHub Actions** (사용자 승인 2026-11-18, 결정 `d-20261118-setup-android-ci`): 워크플로 `.github/workflows/android-apk.yml`(`Android APK`)이 요청할 때마다 최신 `main`으로 만들고 확인을 통과하면 GitHub Release `apk/0.1.N`에 올린다. Claude 토큰을 쓰지 않으므로 `/next`는 만들지 않는다(클라우드·PC 공통).
- 수치표: 워크플로는 도감을 읽지 못한다. APK에 도감 수치를 넣으려면 먼저 `/next`(또는 수동 세션)가 `build.md` 0 점검으로 `main`에 반영한 뒤 실행한다. 메인 세션이 `actions_run_trigger`로 실행할 때는 0 점검을 먼저 한다.
- 요청: 사용자가 GitHub 앱 → Actions → `Android APK` → Run workflow. 작업 기록 `requests`로 APK를 요청받았을 때만 메인 세션이 GitHub 도구 `actions_run_trigger`로 실행한다(결과는 기다리지 않는다).
- 순서: 같은 커밋으로 이미 만든 `apk/*` 태그가 있으면 건너뜀(`force`로 다시) → ① 전체 테스트 → ② headless 시작 화면(SCRIPT ERROR 없음) → ③ `--export-release "Android"`(version/code=N, version/name=`0.1.N`, 저장소 파일은 바꾸지 않음) → ④ apksigner·aapt로 서명·패키지·버전 검사 → ⑤ Release(본문: 커밋·KST 시각·이전 APK 이후 커밋 목록). 하나라도 실패하면 올리지 않는다.
- 받기: GitHub 앱 → Releases → 최신 → `__EXE_NAME__-0.1.N.apk`. 비공개 저장소라 폰 브라우저에 GitHub 로그인이 필요하다.
- 서명 키: 저장소 Secret `ANDROID_DEBUG_KEYSTORE_B64`(별칭 `androiddebugkey`/암호 `android`, PKCS12). **2026-12-01 집 PC에서 새로 만든 키**로 등록했다(사용자 승인) — 원본은 집 PC의 `%APPDATA%\Godot\keystores\debug.keystore`이고 백업해 둔다. `apk/0.1.11`부터 이 키로 서명해 덮어 설치된다(0.1.10 이하는 임시 키라 한 번 지우고 설치). **노트북의 `debug.keystore`와 다른 키**라 노트북 수동 빌드(예비)는 덮어 설치되지 않는다 — 맞추려면 집 PC의 파일을 노트북 같은 경로로 복사한다. Secret을 지우거나 다른 키로 바꾸면 다시 지워야 설치되므로 바꾸지 않는다. Secret이 없으면 임시 키로 서명하고 Release에 "이전 버전을 지운 뒤 설치"를 적는다. 등록(PC PowerShell): `[Convert]::ToBase64String([IO.File]::ReadAllBytes("$env:APPDATA\Godot\keystores\debug.keystore")) | Set-Clipboard` → GitHub 저장소 Settings → Secrets and variables → Actions → New repository secret에 붙여 넣기.
- `apk/*` 태그는 Release가 만든다. `verified/*`와 달리 검증 표시가 아니다. 옮기거나 지우지 않는다. 패키지 이름 `kr.weaponworkshop.prototype`은 임시값이고 디버그 키 서명이라 스토어 배포용이 아니다.
- PC 수동 빌드(예비): `main`에서 `& "<console exe>" --headless --path __PROJECT_DIR__ --export-debug "Android" "__PROJECT_DIR__\build\android\__EXE_NAME__.apk"`. JDK 17, Android SDK(`%LOCALAPPDATA%\Android\Sdk` — platform-tools, build-tools 35.0.1, platforms android-35), 디버그 키, 편집기 설정 `export/android/java_sdk_path`·`android_sdk_path`가 PC에 있다.
