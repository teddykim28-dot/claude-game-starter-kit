#!/usr/bin/env python3
"""아티팩트 반영 대기 찾기 — /next 0단계 3 '반영 대기 확인'이 쓴다.

화면 구도 보드 `screens`의 `review.status`와 스테이지 편집기 `tables`의 `apply.status`는
중첩 필드라 ArtifactData `query`의 조건(where)으로 거를 수 없다(서버가 where_field로 거절).
그래서 문서를 `out_dir`로 파일에 저장하고 이 스크립트로 거른다. 문서 내용은 대화에 싣지 않는다.

사용:
    python3 tools/pending_scan.py <저장 폴더>          # 다 본 뒤 폴더를 지운다
    python3 tools/pending_scan.py <저장 폴더> --keep   # 폴더를 남긴다

저장 폴더 아래 `screens/*.json`, `tables/*.json`(ArtifactData out_dir 형식)을 읽는다.
출력(한 줄): `NONE` 또는 `PENDING screens=<id,...> tables=<id,...>`.
"""
from __future__ import annotations

import json
import shutil
import sys
from pathlib import Path


def _status(doc: dict, field: str) -> str:
    value = doc.get(field)
    if isinstance(value, dict):
        return str(value.get("status", ""))
    return ""


def scan(root: Path) -> dict[str, list[str]]:
    found: dict[str, list[str]] = {"screens": [], "tables": []}
    rules = {"screens": "review", "tables": "apply"}
    for coll, field in rules.items():
        for path in sorted((root / coll).glob("*.json")):
            try:
                doc = json.loads(path.read_text(encoding="utf-8"))
            except (OSError, ValueError):
                continue
            if isinstance(doc, dict) and _status(doc, field) == "requested":
                found[coll].append(path.stem)
    return found


def main(argv: list[str]) -> int:
    args = [a for a in argv if not a.startswith("--")]
    if len(args) != 1:
        print(__doc__.strip().splitlines()[0])
        print("사용: python3 tools/pending_scan.py <저장 폴더> [--keep]")
        return 2
    root = Path(args[0])
    found = scan(root)
    if "--keep" not in argv and root.is_dir():
        shutil.rmtree(root, ignore_errors=True)
    if not any(found.values()):
        print("NONE")
    else:
        print("PENDING " + " ".join(f"{k}={','.join(v) or '-'}" for k, v in found.items()))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
