#!/usr/bin/env python3
"""Check an app's String Catalogs against the translation rules in AGENTS.md. It never translates.

    scripts/localization.py check                                 # every catalog under the current folder
    scripts/localization.py check --agents AGENTS.md --project App.xcodeproj/project.pbxproj  Path/Localizable.xcstrings

The languages come from the table in the template's translations block (`<!-- template:translations:start -->`), so
the list lives in one place. A check fails, naming the key and the language, when:
- a catalog or the project has a language outside the list, or lacks one;
- a string has no comment;
- a language is missing, empty, or not marked translated;
- a translation drops or changes a placeholder, or misses a plural form the language has;
- a term listed under "Never translate:" in AGENTS.md is translated.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path

BLOCK = re.compile(r"<!-- template:translations:start -->(.*?)<!-- template:translations:end -->", re.S)
TABLE_ROW = re.compile(r"^\|\s*[^|]+?\s*\|\s*([A-Za-z]{2,3}(?:-[A-Za-z]+)?)\s*\|\s*$", re.M)
PLACEHOLDER = re.compile(r"%(?:(\d+)\$)?[-+ #0]*\d*(?:\.\d+)?(?:ll|l|h|hh|z|t|j|q|L)?([@dDiuUxXoOfeEgGcCsSpaA])")
REGIONS = re.compile(r"knownRegions = \((.*?)\);", re.S)
PLURALS = {
    "en": {"one", "other"}, "zh-Hans": {"other"}, "hi": {"one", "other"}, "es": {"one", "many", "other"},
    "bn": {"one", "other"}, "fr": {"one", "many", "other"}, "ar": {"zero", "one", "two", "few", "many", "other"},
    "pt-BR": {"one", "many", "other"}, "ja": {"other"},
}
IGNORED_FOLDERS = {"build", ".build", "DerivedData", "SourcePackages", ".git", ".components", ".template"}


def languages_from(agents: str) -> list[str]:
    block = BLOCK.search(agents)
    if not block:
        raise ValueError("AGENTS.md has no template translations block (<!-- template:translations:start -->)")
    codes = [code for code in TABLE_ROW.findall(block.group(1)) if code.lower() != "code"]
    if not codes:
        raise ValueError("the translations block has no language table")
    return codes


def never_translate(agents: str) -> list[str]:
    terms: list[str] = []
    for line in agents.splitlines():
        if "never translate:" in line.lower():
            terms += [term.strip(" `*") for term in line.split(":", 1)[1].split(",") if term.strip(" `*")]
    return terms


def placeholders(value: str) -> Counter:
    """The format specifiers in a string, by type, ignoring order and position numbers."""
    found = Counter()
    for _, kind in PLACEHOLDER.findall(value.replace("%%", "")):
        found["d" if kind in "dDiuU" else kind] += 1
    return found


def has_word(text: str, term: str) -> bool:
    return re.search(rf"(?<!\w){re.escape(term)}(?!\w)", text) is not None


def is_checked(entry: dict) -> bool:
    """Strings Xcode marks stale, or the app marks not to translate, are left out."""
    return entry.get("shouldTranslate") is not False and entry.get("extractionState") != "stale"


def units(localization: dict) -> dict[str, dict]:
    """Every string unit in a localization: the plain one, or one per plural form."""
    if "stringUnit" in localization:
        return {"": localization["stringUnit"]}
    plural = localization.get("variations", {}).get("plural", {})
    return {form: variant.get("stringUnit", {}) for form, variant in plural.items()}


def check_catalog(catalog: dict, name: str, languages: list[str], terms: list[str]) -> list[str]:
    problems = []
    source = catalog.get("sourceLanguage", "en")
    for key, entry in sorted(catalog.get("strings", {}).items()):
        if not is_checked(entry):
            continue
        where = f"{name}: '{key}'"
        if not entry.get("comment", "").strip():
            problems.append(f"{where} has no comment")
        localizations = entry.get("localizations", {})
        for extra in sorted(set(localizations) - set(languages)):
            problems.append(f"{where} has {extra}, which isn't one of the languages")
        english = units(localizations.get(source, {})) or {"": {"value": key}}
        reference = placeholders(next(iter(english.values())).get("value", key))
        is_plural = "variations" in localizations.get(source, {})
        for language in languages:
            if language not in localizations:
                problems.append(f"{where} has no {language}")
                continue
            found = units(localizations[language])
            if is_plural:
                missing = PLURALS.get(language, {"other"}) - set(found)
                if missing:
                    problems.append(f"{where} in {language} lacks the plural forms {', '.join(sorted(missing))}")
            for form, unit in found.items():
                label = f"{language}{' ' + form if form else ''}"
                value = unit.get("value", "")
                if unit.get("state") != "translated":
                    problems.append(f"{where} in {label} isn't marked translated")
                if not value.strip():
                    problems.append(f"{where} in {label} is empty")
                    continue
                if placeholders(value) != reference and not (form in ("zero", "one", "two") and not placeholders(value)):
                    problems.append(f"{where} in {label} changes the placeholders: {dict(placeholders(value))} vs {dict(reference)}")
                for term in terms:
                    if has_word(key, term) and not has_word(value, term):
                        problems.append(f"{where} in {label} translates '{term}', which is never translated")
    return problems


def check_project(pbxproj: str, name: str, languages: list[str]) -> list[str]:
    match = REGIONS.search(pbxproj)
    if not match:
        return [f"{name} has no knownRegions"]
    regions = {region.strip().strip('"') for region in match.group(1).replace("\n", "").split(",") if region.strip()}
    regions.discard("Base")
    problems = [f"{name} has {extra}, which isn't one of the languages" for extra in sorted(regions - set(languages))]
    problems += [f"{name} lacks {missing}" for missing in languages if missing not in regions]
    return problems


def summary(catalogs: dict[str, dict], languages: list[str]) -> str:
    lines = ["| Language | Missing | Not translated |", "| -- | -- | -- |"]
    for language in languages:
        missing = untranslated = 0
        for catalog in catalogs.values():
            for entry in filter(is_checked, catalog.get("strings", {}).values()):
                localization = entry.get("localizations", {}).get(language)
                if localization is None:
                    missing += 1
                elif any(unit.get("state") != "translated" for unit in units(localization).values()):
                    untranslated += 1
        lines.append(f"| {language} | {missing} | {untranslated} |")
    return "\n".join(lines)


def find(root: Path, pattern: str) -> list[Path]:
    return sorted(path for path in root.rglob(pattern) if not IGNORED_FOLDERS & set(path.relative_to(root).parts))


def check(root: Path, agents_path: Path | None, projects: list[Path], catalog_paths: list[Path], summary_path: Path | None) -> int:
    agents_path = agents_path or root / "AGENTS.md"
    agents = agents_path.read_text(encoding="utf-8")
    languages = languages_from(agents)
    terms = never_translate(agents.split("<!-- template:translations:end -->")[-1])
    catalog_paths = catalog_paths or find(root, "*.xcstrings")
    projects = projects or find(root, "project.pbxproj")
    catalogs = {str(path): json.loads(path.read_text(encoding="utf-8")) for path in catalog_paths}
    problems = []
    for name, catalog in catalogs.items():
        problems += check_catalog(catalog, name, languages, terms)
    for project in projects:
        problems += check_project(project.read_text(encoding="utf-8"), str(project), languages)
    report = summary(catalogs, languages)
    if summary_path:
        with summary_path.open("a", encoding="utf-8") as file:
            file.write("### Translations\n\n" + report + "\n")
    for problem in problems:
        print(problem, file=sys.stderr)
    if problems:
        return 1
    print(f"Translations OK: {sum(len(c.get('strings', {})) for c in catalogs.values())} strings in {len(catalogs)} catalogs, {len(languages)} languages")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    commands = parser.add_subparsers(dest="command", required=True)
    run = commands.add_parser("check")
    run.add_argument("catalogs", nargs="*", type=Path)
    run.add_argument("--root", type=Path, default=Path.cwd())
    run.add_argument("--agents", type=Path, help="defaults to <root>/AGENTS.md")
    run.add_argument("--project", type=Path, action="append", default=[], help="a project.pbxproj; defaults to every one under <root>")
    run.add_argument("--summary", type=Path, help="appends a Markdown table; CI passes $GITHUB_STEP_SUMMARY")
    args = parser.parse_args(argv)
    try:
        return check(args.root.resolve(), args.agents, args.project, args.catalogs, args.summary)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
