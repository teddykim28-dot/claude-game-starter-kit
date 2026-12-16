#!/usr/bin/env python3
"""재검토 대기열 — /next 0단계 3 '반영 대기 확인' 6번과 run.md '재검토 대기열'이 쓴다.

작업 기록 `decisions`에서 사용자가 사후 확인한 것(`review`·`reverted`·`approved`) 가운데
아직 게임에 다 들어가지 않은 것을 사용자가 표시한 순서(updatedAt이 이른 것부터)로 늘어놓는다.
`decisions`를 `status in [review, reverted, approved]`로 `out_dir`에 저장한 뒤 이 스크립트로 거른다.
문서 내용은 대화에 싣지 않는다.

대기열에 넣는 것 (2026-12-10 사용자 지시 SETUP review-queue):
- `status`가 `review`·`reverted`: `applied`가 true가 아니고, `superseded`·`needsUser`·`token`이 true가 아니고,
  `note`가 비어 있지 않은 것. `specApplied`가 true면 명세는 끝나고 코드만 남은 것(`code`).
- `status`가 `approved`이고 `rule`이 true: `applied`가 true가 아닌 것(명세 `(확정)` 표시만 남음, `approve`).

사용:
    python3 tools/review_queue.py <저장 폴더>          # 다 본 뒤 폴더를 지운다
    python3 tools/review_queue.py <저장 폴더> --keep   # 폴더를 남긴다

출력:
    NONE
  또는
    QUEUE <건수> oldest=<YYYY-MM-DD KST> ids=<ID,…(가장 오래된 항목의 ID부터)>
    <문서 ID> <기능 ID> <YYYY-MM-DD KST> <spec|code|approve>   (한 줄에 한 건, 오래된 것부터)
"""
from __future__ import annotations

import datetime as _dt
import json
import shutil
import sys
from pathlib import Path

_KST = _dt.timezone(_dt.timedelta(hours=9))


def _truthy(doc: dict, key: str) -> bool:
    return doc.get(key) is True


def _when(doc: dict, fallback: float) -> float:
    for key in ("updatedAt", "createdAt"):
        value = doc.get(key)
        if isinstance(value, (int, float)) and value > 0:
            return float(value)
    return fallback


def _kind(doc: dict) -> str:
    status = str(doc.get("status", ""))
    if _truthy(doc, "applied") or _truthy(doc, "token"):
        return ""
    if status == "approved":
        return "approve" if _truthy(doc, "rule") else ""
    if status not in ("review", "reverted"):
        return ""
    if _truthy(doc, "superseded") or _truthy(doc, "needsUser"):
        return ""
    if not str(doc.get("note", "")).strip():
        return ""
    return "code" if _truthy(doc, "specApplied") else "spec"


def _load(path: Path) -> dict | None:
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(raw, dict):
        return None
    data = raw.get("data")
    return data if isinstance(data, dict) else raw


def scan(root: Path) -> list[tuple[float, str, str, str]]:
    folder = root / "decisions" if (root / "decisions").is_dir() else root
    rows: list[tuple[float, str, str, str]] = []
    for path in sorted(folder.glob("*.json")):
        doc = _load(path)
        if doc is None:
            continue
        kind = _kind(doc)
        if not kind:
            continue
        when = _when(doc, path.stat().st_mtime * 1000)
        rows.append((when, path.stem, str(doc.get("feature", "?")), kind))
    rows.sort()
    return rows


def _day(ms: float) -> str:
    return _dt.datetime.fromtimestamp(ms / 1000, _KST).strftime("%Y-%m-%d")


def main(argv: list[str]) -> int:
    args = [a for a in argv if not a.startswith("--")]
    if len(args) != 1:
        print("사용: python3 tools/review_queue.py <저장 폴더> [--keep]")
        return 2
    root = Path(args[0])
    rows = scan(root)
    if "--keep" not in argv and root.is_dir():
        shutil.rmtree(root, ignore_errors=True)
    if not rows:
        print("NONE")
        return 0
    order: list[str] = []
    for _, _, feature, _ in rows:
        if feature not in order:
            order.append(feature)
    print(f"QUEUE {len(rows)} oldest={_day(rows[0][0])} ids={','.join(order)}")
    for when, doc_id, feature, kind in rows:
        print(f"{doc_id} {feature} {_day(when)} {kind}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
