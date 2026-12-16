#!/usr/bin/env bash
# Claude Code 클라우드 환경 설정 스크립트 (Ubuntu 24.04, root, 저장소 clone 뒤 실행).
# claude.ai/code → 환경 편집 → Setup script 칸에 이 파일 내용을 그대로 붙여 넣는다.
# 5분 안에 끝나면 환경 스냅샷으로 캐시되어 다음 세션부터는 다시 받지 않는다.
set -euo pipefail

GODOT_VERSION="4.7.2"
NAME="Godot_v${GODOT_VERSION}-stable_linux.x86_64"
URL="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/${NAME}.zip"
DEST="/opt/godot-${GODOT_VERSION}"

# gdlint(tools/lint.sh) — SETUP 2026-11-14 도구 도입
if ! command -v gdlint >/dev/null 2>&1; then
  pip install -q "gdtoolkit==4.*" || pip install -q --break-system-packages "gdtoolkit==4.*"
fi

if command -v godot >/dev/null 2>&1 && godot --version 2>/dev/null | grep -q "^${GODOT_VERSION}\.stable"; then
  echo "godot ${GODOT_VERSION} already installed"
  exit 0
fi

tmp="$(mktemp -d)"
curl -fsSL --retry 3 -o "$tmp/godot.zip" "$URL"
mkdir -p "$DEST"
if command -v unzip >/dev/null 2>&1; then
  unzip -q -o "$tmp/godot.zip" -d "$DEST"
else
  python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$tmp/godot.zip" "$DEST"
fi
chmod +x "$DEST/$NAME"
ln -sf "$DEST/$NAME" /usr/local/bin/godot
rm -rf "$tmp"
godot --version
