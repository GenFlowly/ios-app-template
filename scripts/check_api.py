#!/usr/bin/env python3
"""Fail when the package's public API breaks against the last release, unless the PR is a major release.

    scripts/check_api.py                        # against the newest v* tag reachable from HEAD
    MAJOR_LABEL=true scripts/check_api.py       # the PR has the `major` label, so a break is allowed
    scripts/check_api.py --baseline v1.2.0      # against a given tag or commit
    scripts/check_api.py --package-dir ../lib   # another package

The comparison is `swift package diagnose-api-breaking-changes <tag>`. Before the first release there is no tag,
so the check says so and passes. A shallow clone has no tags to find, so it fails instead of passing by accident.
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

RELEASE_TAGS = "v[0-9]*"
BREAKAGE = re.compile(r"API breakage: (.+?)(?:\s+\[#api-digester-breaking-change\])?$")
NO_TAG = ("No names found", "No tags can describe")


class CheckError(Exception):
    pass


def run(command: list[str], cwd: Path) -> subprocess.CompletedProcess:
    return subprocess.run(command, cwd=cwd, capture_output=True, text=True)


def last_release(package_dir: Path) -> str | None:
    shallow = run(["git", "rev-parse", "--is-shallow-repository"], package_dir)
    if shallow.returncode != 0:
        raise CheckError(f"{package_dir} is not a git checkout: {shallow.stderr.strip()}")
    if shallow.stdout.strip() == "true":
        raise CheckError("This is a shallow clone, so the release tags may be missing. Check out with fetch-depth: 0.")
    described = run(["git", "describe", "--tags", "--abbrev=0", "--match", RELEASE_TAGS], package_dir)
    if described.returncode == 0:
        return described.stdout.strip()
    if any(reason in described.stderr for reason in NO_TAG):
        return None
    raise CheckError(f"git describe failed: {described.stderr.strip()}")


def breaking_changes(output: str) -> list[str]:
    changes: list[str] = []
    for line in output.splitlines():
        match = BREAKAGE.search(line.strip())
        if match and match.group(1) not in changes:
            changes.append(match.group(1))
    return changes


def counted(changes: list[str]) -> str:
    return f"{len(changes)} breaking change{'' if len(changes) == 1 else 's'}"


def is_major(value: str | None) -> bool:
    return (value or "").strip().lower() in ("true", "1", "yes")


def summarize(text: str) -> None:
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as handle:
            handle.write(f"### API check\n\n{text}\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--package-dir", type=Path, default=Path.cwd())
    parser.add_argument("--baseline", help="tag or commit to compare against; defaults to the last release tag")
    args = parser.parse_args(argv)
    package_dir = args.package_dir.resolve()

    try:
        baseline = args.baseline or last_release(package_dir)
    except CheckError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1
    if baseline is None:
        note = "No release tag yet, so there is no public API to compare against. The check starts with the first release."
        print(f"::notice::{note}")
        summarize(note)
        return 0

    result = run(["swift", "package", "diagnose-api-breaking-changes", baseline], package_dir)
    print(result.stdout, end="")
    print(result.stderr, end="", file=sys.stderr)
    changes = breaking_changes(result.stdout + "\n" + result.stderr)

    if not changes and result.returncode == 0:
        print(f"API check OK: no breaking changes against {baseline}")
        summarize(f"No breaking changes against {baseline}.")
        return 0
    if not changes:
        print(f"::error::swift package diagnose-api-breaking-changes failed (exit {result.returncode}) without naming a break. See the log above.", file=sys.stderr)
        summarize(f"The comparison against {baseline} failed. See the job log.")
        return 1

    listed = "\n".join(f"- {change}" for change in changes)
    if is_major(os.environ.get("MAJOR_LABEL")):
        print(f"::warning::{counted(changes)} against {baseline}, allowed by the major label. Release them as a major version with upgrade notes in CHANGELOG.md.")
        summarize(f"{counted(changes)} against {baseline}, allowed by the `major` label:\n\n{listed}")
        return 0
    for change in changes:
        print(f"::error::API breakage against {baseline}: {change}", file=sys.stderr)
    print(
        "A public API break needs a major release: add the `major` label to the PR and upgrade notes to CHANGELOG.md.",
        file=sys.stderr,
    )
    summarize(f"{counted(changes)} against {baseline}. Without the `major` label the check fails:\n\n{listed}")
    return 1


if __name__ == "__main__":
    sys.exit(main())
