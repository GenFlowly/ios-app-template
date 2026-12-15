#!/usr/bin/env python3
"""Keep an app's AGENTS.md in line with the template's and the component library's blocks.

    scripts/agents_check.py check --blocks <template>/agents --blocks <components>/agents [--allow-prompts] AGENTS.md
    scripts/agents_check.py sync  --blocks <template>/agents --blocks <components>/agents AGENTS.md

Each file in a blocks folder is one block between `<!-- <owner>:<name>:start -->` and `<!-- <owner>:<name>:end -->`.
`check` fails when a block is missing or differs from its file (an edit by hand), when the app's own section still has
a `<…>` prompt from the starter, or when CLAUDE.md doesn't import AGENTS.md. `sync` rewrites every block from its file,
adds missing ones at the end and leaves the app's own section alone; upgrades use it.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

MARKER = re.compile(r"<!-- ([\w-]+):([\w-]+):start -->.*?<!-- \1:\2:end -->", re.S)
PROMPT = re.compile(r"<[A-Za-z][^<>\n]*>")


def blocks_in(folders: list[Path]) -> dict[str, str]:
    """Every block in the folders, by `owner:name`."""
    blocks = {}
    for folder in folders:
        for file in sorted(folder.glob("*.md")):
            text = file.read_text(encoding="utf-8").strip()
            match = MARKER.fullmatch(text)
            if not match:
                raise ValueError(f"{file} isn't one block between start and end markers")
            blocks[f"{match.group(1)}:{match.group(2)}"] = text
    return blocks


def blocks_of(agents: str) -> dict[str, str]:
    return {f"{m.group(1)}:{m.group(2)}": m.group(0) for m in MARKER.finditer(agents)}


def app_section(agents: str) -> str:
    return MARKER.sub("", agents)


def problems(agents: str, claude: str | None, blocks: dict[str, str], allow_prompts: bool) -> list[str]:
    found = []
    present = blocks_of(agents)
    for key, text in blocks.items():
        if key not in present:
            found.append(f"AGENTS.md lacks the {key} block")
        elif present[key].strip() != text:
            found.append(f"AGENTS.md's {key} block was edited by hand; run agents_check.py sync to restore it")
    if not allow_prompts:
        for prompt in PROMPT.findall(app_section(agents).replace("<!--", "").replace("-->", "")):
            found.append(f"AGENTS.md's app section still has the prompt {prompt}")
    if claude is None or "@AGENTS.md" not in claude:
        found.append("CLAUDE.md doesn't import AGENTS.md (it needs a line `@AGENTS.md`)")
    return found


def sync(agents: str, blocks: dict[str, str]) -> str:
    present = blocks_of(agents)
    for key, text in blocks.items():
        if key in present:
            agents = agents.replace(present[key], text)
    missing = [text for key, text in blocks.items() if key not in present]
    if missing:
        agents = agents.rstrip("\n") + "\n\n" + "\n\n".join(missing) + "\n"
    return agents


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("command", choices=["check", "sync"])
    parser.add_argument("agents", type=Path, nargs="?", default=Path("AGENTS.md"))
    parser.add_argument("--blocks", type=Path, action="append", required=True, help="a folder of block files")
    parser.add_argument("--allow-prompts", action="store_true", help="the starter itself, whose app section is prompts")
    args = parser.parse_intermixed_args(argv)

    try:
        blocks = blocks_in(args.blocks)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 1
    agents = args.agents.read_text(encoding="utf-8")
    if args.command == "sync":
        args.agents.write_text(sync(agents, blocks), encoding="utf-8")
        print(f"AGENTS.md has {len(blocks)} blocks, in sync")
        return 0
    claude_path = args.agents.parent / "CLAUDE.md"
    claude = claude_path.read_text(encoding="utf-8") if claude_path.exists() else None
    found = problems(agents, claude, blocks, args.allow_prompts)
    for problem in found:
        print(problem, file=sys.stderr)
    if found:
        return 1
    print(f"AGENTS.md OK: {len(blocks)} blocks match")
    return 0


if __name__ == "__main__":
    sys.exit(main())
