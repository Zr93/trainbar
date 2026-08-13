#!/usr/bin/env python3
"""Small vendored validator for TrainBar's bundled skill metadata."""

from __future__ import annotations

import re
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: validate_skill.py SKILL_DIRECTORY", file=sys.stderr)
        return 2
    root = Path(sys.argv[1])
    skill = root / "SKILL.md"
    metadata = root / "agents" / "openai.yaml"
    if not skill.is_file() or not metadata.is_file():
        print("missing SKILL.md or agents/openai.yaml", file=sys.stderr)
        return 1
    text = skill.read_text(encoding="utf-8")
    match = re.match(r"^---\nname: ([a-z0-9-]+)\ndescription: (.+)\n---\n", text)
    if not match or match.group(1) != root.name:
        print("invalid skill frontmatter", file=sys.stderr)
        return 1
    if "TODO" in text or len(match.group(2).strip()) < 40:
        print("unfinished skill description", file=sys.stderr)
        return 1
    interface = metadata.read_text(encoding="utf-8")
    if f"${root.name}" not in interface or "default_prompt:" not in interface:
        print("invalid skill interface metadata", file=sys.stderr)
        return 1
    print(f"skill validation passed: {root.name}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
