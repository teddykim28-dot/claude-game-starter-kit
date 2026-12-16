---
name: scheduled-task
description: __GAME_NAME__ 저장소에서 15분마다 /next auto를 실행한다
---

/next auto

작업 폴더는 __PROJECT_DIR__ (__GAME_NAME__ 저장소)이다. 이 폴더에서 `/next` 스킬을 인자 `auto`(자동 모드, 예약 작업 전용)로 실행한다. 스킬이 바로 불리지 않으면 그 폴더의 `.claude/skills/next/SKILL.md`를 읽고 인자가 `auto`인 것으로 처음부터 그대로 따른다. 저장소의 CLAUDE.md 규칙을 지키고, 모든 진행 알림과 보고는 한국어로 쓴다. 사람이 보고 있지 않은 무인 실행이므로 사용자에게 묻지 않고, 스킬의 멈춤 조건에 걸리면 그 자리에서 멈추고 보고한다.