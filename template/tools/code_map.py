#!/usr/bin/env python3
"""코드 지도 만들기 — 명세 6절 '구현 근거'에 넣을 글을 만든다.

`검증 완료` 때 메인 세션이 DB 추적 속성(코드 경로·핵심 함수·테스트)을 정하면 이 스크립트로
파일별 클래스·시그널·공개 함수(공용 파일은 이 ID 관련 함수와 줄 번호만)를 뽑아 6절에 그대로 넣는다.
수정(재작업·명세 개정·리뷰 반영) 때 구현·검토 에이전트가 코드 전체를 다시 훑지 않고
이 표의 파일부터 열게 하기 위해서다(2026-11-22 사용자 지시 SETUP code-map).

사용:
    python3 tools/code_map.py <ID> <검증 커밋> --paths "<코드 경로>" --funcs "<핵심 함수>" --tests "<테스트>"

인자 글은 Notion 속성 원문을 그대로 넣어도 된다(`\\_` 이스케이프, `[a.gd](http://a.gd)` 자동 링크를 푼다).
경로에 폴더가 없으면 앞 경로의 폴더 → 저장소에서 같은 이름이 하나뿐인 파일 → `data/` 아래 순으로 찾는다.
찾지 못한 경로는 `?`를 붙여 그대로 둔다. 출력은 Notion 마크다운(표 + 두 줄).
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH_RE = re.compile(r"[A-Za-z0-9_./\-]+\.(?:gd|json|tscn|cfg|tres|csv)")
FUNC_RE = re.compile(r"^(?:static\s+)?func\s+(\w+)", re.M)


def clean(text: str) -> str:
    text = re.sub(r"\[([^\]]*)\]\(https?://[^)]*\)", r"\1", text or "")
    return text.replace("\\_", "_").replace("\\~", "~").replace("\\*", "*").strip()


def repo_files() -> list[str]:
    out = subprocess.run(["git", "-C", ROOT, "ls-files"], capture_output=True, text=True, check=True)
    return out.stdout.split()


def find_paths(text: str, files: list[str]) -> list[str]:
    fileset = set(files)
    by_name: dict[str, list[str]] = {}
    for f in files:
        by_name.setdefault(os.path.basename(f), []).append(f)
    found: list[str] = []
    last_dir = ""
    for m in PATH_RE.finditer(text):
        p = m.group(0).lstrip("./")
        same = by_name.get(os.path.basename(p), [])
        if p in fileset:
            pass
        elif last_dir and os.path.join(last_dir, p) in fileset:
            p = os.path.join(last_dir, p)
        elif len(same) == 1:
            p = same[0]
        elif [x for x in same if x.startswith("data/")]:
            p = [x for x in same if x.startswith("data/")][0]
        else:
            p = "?" + p
        if p not in found:
            found.append(p)
        if not p.startswith("?"):
            last_dir = os.path.dirname(p)
    return found


def listed(names: list[str], limit: int) -> str:
    s = ", ".join(f"`{n}`" for n in names[:limit])
    return s + (f" 외 {len(names) - limit}개" if len(names) > limit else "")


def file_row(sid: str, path: str, funcs_text: str) -> str:
    if path.startswith("?") or not path.endswith(".gd"):
        return f"| `{path}` |  |  |  |"
    with open(os.path.join(ROOT, path), encoding="utf-8") as fh:
        src = fh.read()
    cls = re.search(r"^class_name\s+(\w+)", src, re.M)
    signals = re.findall(r"^signal\s+(\w+)", src, re.M)
    public = [f for f in FUNC_RE.findall(src) if not f.startswith("_")]
    consts = re.findall(r"^const\s+(\w+)", src, re.M)
    own = sid.lower().replace("-", "_") in os.path.basename(path)
    funcs = listed(public, 10)
    if not public and consts:
        funcs = "상수 " + listed(consts, 8)
    elif not own and public:
        wanted = set(re.findall(r"\b(_?\w+)\b", funcs_text))
        hits = [f"`{m.group(1)}`:{src.count(chr(10), 0, m.start()) + 1}"
                for m in FUNC_RE.finditer(src) if m.group(1) in wanted]
        funcs = ("이 ID 관련: " + ", ".join(hits[:10])) if hits else f"(공용 파일, 공개 함수 {len(public)}개 — grep으로 찾기)"
    return f"| `{path}` | {f'`{cls.group(1)}`' if cls else ''} | {listed(signals, 6)} | {funcs} |"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("sid")
    ap.add_argument("commit")
    ap.add_argument("--paths", default="")
    ap.add_argument("--funcs", default="")
    ap.add_argument("--tests", default="")
    a = ap.parse_args()
    paths_text, funcs_text, tests_text = clean(a.paths), clean(a.funcs), clean(a.tests)
    files = repo_files()
    lines = [
        f"코드 지도 — 검증 커밋 `{a.commit}` 기준. **수정할 때는 이 표의 파일부터 연다.** "
        "그 밖의 파일은 grep으로 위치만 찾아 필요한 범위만 읽는다. "
        "`이름`:줄 번호는 기준 커밋 값이라 어긋나면 이름으로 grep한다.",
        "",
        "| 파일 | 클래스 | 시그널 | 공개 함수·상수 |",
        "| --- | --- | --- | --- |",
    ]
    paths = find_paths(paths_text, files)
    lines += [file_row(a.sid, p, funcs_text) for p in paths] or ["| (코드 경로 없음) |  |  |  |"]
    # 코드 서식으로 감싸 Notion이 `a.gd`·`X.load` 같은 이름을 웹 링크로 바꾸지 않게 한다.
    lines += ["", f"- 핵심 함수: `{funcs_text}`" if funcs_text else "- 핵심 함수: (없음)",
              f"- 테스트: `{tests_text}`" if tests_text else "- 테스트: (없음)"]
    sys.stdout.write("\n".join(lines) + "\n")
    missing = [p for p in paths if p.startswith("?")]
    if missing:
        sys.stderr.write("경로를 찾지 못함: " + ", ".join(missing) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
