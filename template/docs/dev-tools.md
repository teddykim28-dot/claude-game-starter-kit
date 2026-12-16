# 개발 도구 (카메라 애드온 · 화면 캡처 · 에디터 연결 MCP · 테스트 플레이)

> CLAUDE.md '기술 기준'에서 옮긴 내용(2026-11-19 SETUP 토큰 절약). 문장은 그대로 옮겼고 규칙은 바뀌지 않았다. 이 도구를 쓸 때만 읽는다.

- **카메라 구도 애드온** — **아직 이 저장소에 없음**(`addons/` 폴더 없음, 2026-11-30 확인. 아래는 들일 때의 기준이고, 들이려면 사용자 승인을 받아 SETUP으로): `addons/phantom_camera`(phantom-camera v0.11.0.4, MIT, C#·예제 제외, 자동 로드 `PhantomCameraManager`, 업데이트 확인 끔). 따라가기·데드존·줌·카메라 전환은 이것으로 하고, CAM-01 `CamDirector`는 Camera2D `offset`만 흔들어 함께 쓴다(공존 확인). **어떤 장면에서 어떤 구도를 쓸지는 게임 규칙이라 명세(구도 ID) 없이 붙이지 않는다.** 애드온 갱신은 폴더를 통째로 바꾸는 SETUP 작업으로 한다.
- **화면 캡처** (2026-11-14 도입): `bash tools/capture.sh <res://씬.tscn> [--size=405x720,360x800] [--at=1,3] [--tap=X,Y@T]` → `build/capture/*.png`. 판정 없는 검토용이고 클라우드는 Xvfb(opengl3)로, PC는 기본 드라이버로 그린다(노트북에서 opengl3가 멈춰 2026-12-08 바꿈, `CAPTURE_DRIVER`로 지정 가능). 크기마다 90초(`CAPTURE_TIMEOUT`)가 지나면 끊는다. 플레이 저장 파일은 건드리지 않는다. 옵션은 `tools/capture/capture.gd` 머리말.
- **에디터 연결 MCP** — **아직 이 저장소에 없음**(`addons/godot_ai`·`editor.cmd` 없음, 2026-11-30 확인. 아래는 들일 때의 기준이고, 들이려면 사용자 승인을 받아 SETUP으로): `addons/godot_ai`(godot-ai v4.4.1, MIT). PC에서 `editor.cmd`로 에디터를 열면(사용 통계 끔) 서버가 뜨고, Godot AI 독에서 `godot_ai/mcp_client_scope`를 `local`로 두고 Configure → Claude Code를 다시 시작하면 `mcp__godot-ai__*` 도구가 생긴다. 에디터가 켜져 있을 때만 쓴다. 우리 화면은 대부분 코드로 노드를 만들어 에디터 씬 트리에는 뿌리만 보이므로, 주로 실행 중 화면·로그 확인용이다. 게임 쪽 자동 로드 `_mcp_game_helper`는 디버거 연결이 없으면 아무것도 하지 않는다.
- **에디터를 열고 저장하면 `project.godot`의 주석이 지워진다.** 커밋 전에 `git diff project.godot`을 보고 지워진 주석은 되살린다.
- **테스트 플레이 (PC)**
  - 바로 실행: 저장소 루트의 `play.cmd` (에디터·내보내기 없이 현재 코드로 시작 화면부터 실행. 창은 갤럭시 S23 Ultra 비율(1440×3088을 노트북 화면에 맞춘 448×960)이 기본(2026-12-16 사용자 지정) — 테스트 플레이 창을 띄울 때는 늘 이 크기로. 뒤에 Godot 옵션을 덧붙일 수 있다(예 `play.cmd --position 620,20`))
  - 탐험 화면만 (2026-12-06 도입): `play-exped.cmd [--fresh] [--speed=N]` → `tools/play/exped_play.tscn`. 앱을 띄우고 '동료 탐험' 목록을 바로 연다. 저장은 실제 플레이와 따로 `user://play_exped/save.json`이고, 첫 실행(또는 `--fresh`)에 튜토리얼 건너뛰기·모든 구역 클리어·동료(항해사·탐험가 2·고고학자)·장비 8개·다이아 50을 넣는다(개발용 값, 게임 규칙 아님). `--speed=N`은 시계를 N배로 돌린다.
  - 빌드: `export_presets.cfg`의 `Windows Desktop` 프리셋으로 `build/<YYYYMMDD-HHmm>-<커밋>/__EXE_NAME__.exe`에 내보낸다. `build/`는 Git에서 제외. ID가 `검증 완료`될 때마다 `/next`가 만든다(스킬 `run.md` 5단계).
  - 내보내기 템플릿(`%APPDATA%\Godot\export_templates\4.7.2.stable\`)은 사용자 승인 후에만 설치한다.
  - **안드로이드 APK** (사용자 승인 2026-11-18): GitHub Actions `Android APK`를 Run workflow로 요청하면 최신 `main`을 테스트·시작 확인·서명 검사한 뒤 Release `apk/0.1.N`에 올린다. 폰은 GitHub 앱 Releases에서 받는다. Claude 토큰 0. 세부·키 등록은 스킬 `build.md`.
