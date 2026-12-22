#!/usr/bin/env python3
"""Prints the section of CHANGELOG.md for a version (python3 tools/release_notes.py
1.2.0). Fails if there is none: write it before tagging."""
import pathlib
import re
import sys

version = sys.argv[1] if len(sys.argv) > 1 else ""
text = (pathlib.Path(__file__).resolve().parent.parent / "CHANGELOG.md").read_text(
    encoding="utf-8")
m = re.search(r"^## \[" + re.escape(version) + r"\][^\n]*\n(.*?)(?=^## \[|\Z)", text,
              re.MULTILINE | re.DOTALL)
if not version or not m:
    sys.exit(f"CHANGELOG.md has no section '## [{version}]'")
print(m.group(1).strip())
