#!/usr/bin/env python3
"""Fail when a target's line coverage in an xcresult is under the threshold in coverage.json.

    scripts/coverage_gate.py build/package.xcresult --config coverage.json
    scripts/coverage_gate.py build/tests.xcresult --config coverage.json --summary coverage.md

coverage.json names the targets to gate and the threshold they share:

    {"threshold": 85, "targets": ["ObservabilityKit", "SentryAdapter", "ConfigKit", "Example.app"]}

A target is named as `xcrun xccov view --report` shows it: a package module by its name, an app with `.app`.
A gated target missing from the report fails, so a renamed module can't drop out of the gate. A target with no
executable lines (only constants, say) is n/a and passes.

Only test code and #Preview blocks are left out. Test targets are never gated. A #Preview block's code is the
`Preview` macro's expansion, whose functions carry the expansion's name (`…7PreviewfMf_15PreviewRegistryfMu_…`),
so a function xccov lists under that name comes off its file (xccov counts a file's lines as the sum of its
functions'). Xcode 27.2's compiler gives macro expansions no coverage records at all, in a package or an app
target, so there nothing of a #Preview reaches the report and nothing comes off.

The Markdown summary (each target's figure and, for a failing target, its least-covered files) goes to
--summary, or is appended to $GITHUB_STEP_SUMMARY when that is set.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

PREVIEW_EXPANSION = re.compile(r"7PreviewfMf\d*_")
LEAST_COVERED_FILES = 5


class ConfigError(Exception):
    pass


@dataclass(frozen=True)
class FileCoverage:
    path: str
    covered: int
    executable: int


@dataclass(frozen=True)
class TargetResult:
    name: str
    covered: int = 0
    executable: int = 0
    files: tuple[FileCoverage, ...] = ()
    missing: bool = False

    def passes(self, threshold: float) -> bool:
        return not self.missing and (self.executable == 0 or self.covered * 100 >= threshold * self.executable)


@dataclass(frozen=True)
class Gate:
    threshold: float
    results: list[TargetResult] = field(default_factory=list)
    available: tuple[str, ...] = ()

    @property
    def failures(self) -> list[TargetResult]:
        return [result for result in self.results if not result.passes(self.threshold)]


def load_config(path: Path) -> tuple[float, list[str]]:
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise ConfigError(f"{path}: {error}") from error
    threshold = config.get("threshold") if isinstance(config, dict) else None
    targets = config.get("targets") if isinstance(config, dict) else None
    if isinstance(threshold, bool) or not isinstance(threshold, (int, float)) or not 0 < threshold <= 100:
        raise ConfigError(f"{path}: \"threshold\" must be a number above 0 and at most 100")
    if not isinstance(targets, list) or not targets or not all(isinstance(name, str) and name for name in targets):
        raise ConfigError(f"{path}: \"targets\" must be a list of target names")
    return float(threshold), targets


def xccov_report(xcresult: Path) -> dict:
    result = subprocess.run(
        ["xcrun", "xccov", "view", "--report", "--json", str(xcresult)], capture_output=True, text=True
    )
    if result.returncode != 0:
        raise ConfigError(f"xccov could not read {xcresult}: {result.stderr.strip() or result.stdout.strip()}")
    return json.loads(result.stdout)


def load_report(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise ConfigError(f"{path}: {error}") from error


def is_preview(function: dict) -> bool:
    return bool(PREVIEW_EXPANSION.search(function.get("name", "")))


def file_coverage(record: dict) -> FileCoverage:
    previews = [function for function in record.get("functions", []) if is_preview(function)]
    covered = record["coveredLines"] - sum(function["coveredLines"] for function in previews)
    executable = record["executableLines"] - sum(function["executableLines"] for function in previews)
    return FileCoverage(record.get("path") or record["name"], covered, executable)


def target_result(name: str, records: list[dict]) -> TargetResult:
    """A target listed more than once (results merged from different builds) keeps each file's best figure."""
    best: dict[str, FileCoverage] = {}
    for record in records:
        for file_record in record.get("files", []):
            coverage = file_coverage(file_record)
            if coverage.path not in best or coverage.covered > best[coverage.path].covered:
                best[coverage.path] = coverage
    files = tuple(best.values())
    return TargetResult(name, sum(f.covered for f in files), sum(f.executable for f in files), files)


def evaluate(report: dict, threshold: float, targets: list[str]) -> Gate:
    by_name: dict[str, list[dict]] = {}
    for record in report.get("targets", []):
        by_name.setdefault(record["name"], []).append(record)
    results = [
        target_result(name, by_name[name]) if name in by_name else TargetResult(name, missing=True)
        for name in targets
    ]
    return Gate(threshold, results, tuple(sorted(by_name)))


def percent(covered: int, executable: int) -> str:
    return f"{covered * 10000 // executable / 100:.2f}%"


def least_covered(result: TargetResult) -> list[FileCoverage]:
    files = [f for f in result.files if f.executable > 0]
    return sorted(files, key=lambda f: (f.covered / f.executable, -(f.executable - f.covered), f.path))[:LEAST_COVERED_FILES]


def display_path(path: str, root: Path) -> str:
    try:
        return str(Path(path).relative_to(root))
    except ValueError:
        return path


def describe(result: TargetResult, threshold: float) -> str:
    if result.missing:
        return "missing from the report"
    if result.executable == 0:
        return "n/a (no executable lines)"
    figure = f"{percent(result.covered, result.executable)} ({result.covered}/{result.executable} lines)"
    return figure if result.passes(threshold) else f"{figure}, under {threshold:g}%"


def errors(gate: Gate, root: Path) -> list[str]:
    messages = []
    for result in gate.failures:
        if result.missing:
            available = ", ".join(gate.available) or "none"
            messages.append(f"{result.name} is in coverage.json but not in the coverage report. Targets in the report: {available}")
            continue
        files = ", ".join(
            f"{display_path(f.path, root)} {percent(f.covered, f.executable)}" for f in least_covered(result)
        )
        messages.append(f"{result.name} is at {describe(result, gate.threshold)}. Least covered: {files}")
    return messages


def markdown(gate: Gate, root: Path) -> str:
    lines = [
        f"### Line coverage, {gate.threshold:g}% per target",
        "",
        "| Target | Lines covered | Coverage | Result |",
        "| -- | --: | --: | -- |",
    ]
    for result in gate.results:
        if result.missing:
            lines.append(f"| {result.name} | | | Fail: missing from the report |")
        elif result.executable == 0:
            lines.append(f"| {result.name} | 0 / 0 | n/a | Pass |")
        else:
            verdict = "Pass" if result.passes(gate.threshold) else f"Fail: under {gate.threshold:g}%"
            lines.append(
                f"| {result.name} | {result.covered} / {result.executable} | {percent(result.covered, result.executable)} | {verdict} |"
            )
    for result in gate.failures:
        if result.missing:
            continue
        lines += ["", f"#### {result.name}: least-covered files", "", "| File | Lines covered | Coverage |", "| -- | --: | --: |"]
        for f in least_covered(result):
            lines.append(f"| `{display_path(f.path, root)}` | {f.covered} / {f.executable} | {percent(f.covered, f.executable)} |")
    return "\n".join(lines) + "\n"


def write_summary(text: str, summary: Path | None) -> None:
    if summary:
        summary.write_text(text, encoding="utf-8")
    elif os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as handle:
            handle.write(text)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("xcresult", type=Path)
    parser.add_argument("--config", type=Path, required=True, help="coverage.json: threshold and targets")
    parser.add_argument("--summary", type=Path, help="write the Markdown summary here instead of $GITHUB_STEP_SUMMARY")
    parser.add_argument("--report", type=Path, help="output of `xcrun xccov view --report --json`, instead of running it")
    args = parser.parse_args(argv)

    try:
        threshold, targets = load_config(args.config)
        report = load_report(args.report) if args.report else xccov_report(args.xcresult)
    except ConfigError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1

    root = Path.cwd().resolve()
    gate = evaluate(report, threshold, targets)
    for result in gate.results:
        print(f"{result.name}: {describe(result, threshold)}")
    write_summary(markdown(gate, root), args.summary)
    for message in errors(gate, root):
        print(f"::error::{message}", file=sys.stderr)
    if gate.failures:
        return 1
    print(f"Coverage OK: {len(targets)} targets at {threshold:g}% or more")
    return 0


if __name__ == "__main__":
    sys.exit(main())
