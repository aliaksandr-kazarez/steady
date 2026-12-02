#!/usr/bin/env python3
"""Check that every source URL in content/snacks.json resolves (HTTP 200 after redirects).

Network access required. Intended for the weekly CI job and for local runs,
not for every PR. Usage: python3 content/tool/check_links.py
"""
import json
import sys
import urllib.request
from pathlib import Path

path = Path(__file__).resolve().parent.parent / "snacks.json"
sources = json.loads(path.read_text(encoding="utf-8"))["sources"]
failed = 0
for sid, s in sources.items():
    req = urllib.request.Request(s["url"], headers={"User-Agent": "steady-content-link-check"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            ok = r.status == 200
            detail = f"{r.status} {r.geturl()}"
    except Exception as e:  # noqa: BLE001
        ok, detail = False, repr(e)
    print(("ok   " if ok else "FAIL ") + sid + " " + detail)
    failed += not ok
sys.exit(1 if failed else 0)
