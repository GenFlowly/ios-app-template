#!/usr/bin/env python3
"""Fail when a Swift package target imports a module its row in dependencies.json doesn't allow.

    scripts/check_dependencies.py                       # this package, ./dependencies.json
    scripts/check_dependencies.py --package-dir ../lib  # another package, its own dependencies.json

dependencies.json lists the Apple frameworks every target may import ("system") and, per target, the modules
it may import on top of those ("modules"). A target missing from the file is an error too, so a new target
can't skip the check.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

IMPORT = re.compile(
    r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*"
    r"(?:(?:public|package|internal|fileprivate|private)\s+)?"
    r"import\s+(?:(?:typealias|struct|class|enum|protocol|let|var|func)\s+)?"
    r"([A-Za-z_]\w*)"
)


@dataclass(frozen=True)
class Target:
    name: str
    directory: Path


@dataclass(frozen=True)
class Violation:
    file: Path
    line: int
    target: str
    module: str
    allowed: tuple[str, ...]

    def __str__(self) -> str:
        allowed = ", ".join(self.allowed) or "Apple frameworks only"
        return f"{self.file}:{self.line}: {self.target} imports {self.module}, which dependencies.json doesn't allow (allowed: {allowed})"


def dump_package(package_dir: Path) -> dict:
    output = subprocess.run(
        ["swift", "package", "dump-package"], cwd=package_dir, check=True, capture_output=True, text=True
    ).stdout
    return json.loads(output)


def targets_of(package: dict, package_dir: Path) -> list[Target]:
    targets = []
    for target in package["targets"]:
        if target["type"] not in ("regular", "test", "executable"):
            continue
        default = "Tests" if target["type"] == "test" else "Sources"
        path = target.get("path") or f"{default}/{target['name']}"
        targets.append(Target(target["name"], package_dir / path))
    return targets


def imports_in(source: str) -> list[tuple[int, str]]:
    return [(number, match.group(1)) for number, line in enumerate(source.splitlines(), 1) if (match := IMPORT.match(line))]


def check(targets: list[Target], rules: dict, root: Path) -> tuple[list[Violation], list[str]]:
    system = set(rules.get("system", []))
    modules = rules.get("modules", {})
    violations, missing = [], []
    for target in targets:
        if target.name not in modules:
            missing.append(target.name)
            continue
        allowed = system | set(modules[target.name]) | {target.name}
        for file in sorted(target.directory.rglob("*.swift")):
            for line, module in imports_in(file.read_text(encoding="utf-8")):
                if module not in allowed:
                    violations.append(Violation(file.relative_to(root), line, target.name, module, tuple(modules[target.name])))
    return violations, missing


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--package-dir", type=Path, default=Path.cwd())
    parser.add_argument("--rules", type=Path, help="defaults to <package-dir>/dependencies.json")
    parser.add_argument("--dump", type=Path, help="output of `swift package dump-package`, instead of running it")
    args = parser.parse_args(argv)

    package_dir = args.package_dir.resolve()
    rules = json.loads((args.rules or package_dir / "dependencies.json").read_text(encoding="utf-8"))
    package = json.loads(args.dump.read_text(encoding="utf-8")) if args.dump else dump_package(package_dir)
    violations, missing = check(targets_of(package, package_dir), rules, package_dir)

    for name in missing:
        print(f"{name} has no row in dependencies.json. Add the modules it may import.", file=sys.stderr)
    for violation in violations:
        print(violation, file=sys.stderr)
    if missing or violations:
        return 1
    print(f"Dependencies OK: {len(package['targets'])} targets follow dependencies.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
