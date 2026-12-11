#!/usr/bin/env python3
"""Counts the rows of docs/notes/interaction-audit.md that are still open.

A row is closed when its status cell (the last but one) says it is closed (works, fixed, kept, not a conflict), or
when a note in the row marks it closed (**Fixed in commit, **Works (verified, **Kept, **Not a conflict). Only those
two places count: a row whose text merely mentions the word "works" (for example "⌘D works from the grid") stays
open while its status is open.

Usage: scripts/audit-open-rows.py [audit.md] [--list]
"""
import re
import sys
from collections import Counter
from pathlib import Path

ROW = re.compile(r"^\| ([A-Z]\d+[A-Z]?) \|")
CLOSED_STATUS = ("works", "fixed", "kept", "not a conflict")
CLOSED_NOTES = ("**Fixed in commit", "**Works (verified", "**Kept", "**Not a conflict")


def status(line: str) -> str:
    """The status cell: the last but one, counted from the end so a `|` inside an earlier cell cannot shift it."""
    cells = line.rstrip().rstrip("|").rsplit(" | ", 2)
    return cells[-2].strip() if len(cells) == 3 else ""


def is_open(line: str) -> bool:
    if any(note in line for note in CLOSED_NOTES):
        return False
    return not status(line).lower().startswith(CLOSED_STATUS)


def open_rows(text: str) -> list[tuple[str, str]]:
    out = []
    for line in text.splitlines():
        m = ROW.match(line)
        # A row of the audit's tables has six cells (id, item, source, evidence, status, severity).
        if m and line.count(" | ") >= 5 and is_open(line):
            out.append((m.group(1), status(line)))
    return out


def main(argv: list[str]) -> int:
    paths = [a for a in argv if not a.startswith("--")]
    path = Path(paths[0]) if paths else Path(__file__).resolve().parent.parent / "docs/notes/interaction-audit.md"
    rows = open_rows(path.read_text(encoding="utf-8"))
    print(f"open {len(rows)}")
    for s, n in Counter(s for _, s in rows).most_common():
        print(f"  {n:3} {s}")
    if "--list" in argv:
        print(" ".join(r for r, _ in rows))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
