#!/usr/bin/env python3
"""Move an app to a newer release of the template or of the component library.

    upgrade_template.py template 1.4.1 --app . --source .template [--notes build/notes.md] [--resolve]
    upgrade_template.py components 2.2.0 --app . --source .components [--notes build/notes.md] [--resolve]

`--source` is a checkout of that repo at the new release; the weekly upgrade workflow checks it out at the newest tag.

template: sets `.template-version`, the `@v…` refs of the app's workflows that call the template's, and the template
package's exact version in the Xcode project, then rewrites the template's blocks in AGENTS.md.
components: sets the component library's exact version in the Xcode project and rewrites the library's blocks.

Either way it leaves the app's own section of AGENTS.md alone, prints the CHANGELOG entries of every release it moves
past (Upgrade notes first), and with `--notes` writes them to a file for the PR. `--resolve` runs
`xcodebuild -resolvePackageDependencies` so Package.resolved follows. An app already on the version changes nothing.

`--source-as-package` then points the app's package at the `--source` checkout instead of a released version, so the
app builds against unreleased code: the template's CI uses it to upgrade an app made at the last release to the PR.
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import agents_check  # noqa: E402

VERSION = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)$")
RELEASE_HEADING = re.compile(r"^## v?(\d+\.\d+\.\d+)\b.*$", re.M)


@dataclass(frozen=True)
class Kind:
    name: str
    repository: str
    owner: str  # the AGENTS.md marker prefix of its blocks

    @property
    def url(self) -> str:
        return f"https://github.com/GenFlowly/{self.repository}.git"


KINDS = {
    "template": Kind("template", "ios-app-template", "template"),
    "components": Kind("components", "ios-components", "ios-components"),
}


class UpgradeError(Exception):
    pass


def parse(version: str) -> tuple[int, int, int]:
    match = VERSION.match(version.strip())
    if not match:
        raise UpgradeError(f"'{version}' isn't a version such as 1.4.1")
    return tuple(int(part) for part in match.groups())  # type: ignore[return-value]


def text(version: tuple[int, int, int]) -> str:
    return ".".join(map(str, version))


def project_file(app: Path) -> Path:
    projects = sorted(path for path in app.glob("*.xcodeproj/project.pbxproj"))
    if len(projects) != 1:
        raise UpgradeError(f"{app} needs exactly one .xcodeproj at its root, found {len(projects)}")
    return projects[0]


def package_block(pbxproj: str, url: str) -> re.Match:
    block = re.search(
        r"isa = XCRemoteSwiftPackageReference;\s*repositoryURL = \"" + re.escape(url) + r"\";\s*requirement = \{(.*?)\};",
        pbxproj, re.S)
    if not block:
        raise UpgradeError(f"the Xcode project has no package {url}")
    return block


def pinned_package(pbxproj: str, url: str) -> str:
    requirement = package_block(pbxproj, url).group(1)
    if "kind = exactVersion;" not in requirement:
        raise UpgradeError(f"{url} isn't pinned to an exact version in the Xcode project")
    return re.search(r'version = "?([^";]+)"?;', requirement).group(1)


def set_package(pbxproj: str, url: str, version: str) -> str:
    block = package_block(pbxproj, url)
    requirement = re.sub(r'version = "?[^";]+"?;', f'version = "{version}";', block.group(1))
    return pbxproj[:block.start(1)] + requirement + pbxproj[block.end(1):]


def use_local_package(pbxproj: str, url: str, relative_path: str) -> str:
    """Turns the package object for `url` into a local package at `relative_path`, keeping its ID."""
    remote = re.search(
        r"(\t*)(\w+) /\* [^*]*\*/ = \{\s*isa = XCRemoteSwiftPackageReference;\s*repositoryURL = \"" + re.escape(url)
        + r"\";\s*requirement = \{.*?\};\s*\};", pbxproj, re.S)
    if not remote:
        raise UpgradeError(f"the Xcode project has no package {url}")
    indent, object_id = remote.group(1), remote.group(2)
    local = (f'{indent}{object_id} /* XCLocalSwiftPackageReference "{relative_path}" */ = {{\n'
             f'{indent}\tisa = XCLocalSwiftPackageReference;\n{indent}\trelativePath = "{relative_path}";\n{indent}}};')
    return pbxproj[:remote.start()] + local + pbxproj[remote.end():]


def set_workflow_refs(workflow: str, version: str) -> str:
    return re.sub(r"(uses:\s*GenFlowly/ios-app-template/[^@\s]+@)v[\w.\-]+", rf"\g<1>v{version}", workflow)


def releases_between(changelog: str, current: tuple, target: tuple) -> list[tuple[str, str]]:
    """The CHANGELOG entries after `current` up to and including `target`, oldest first."""
    headings = list(RELEASE_HEADING.finditer(changelog))
    entries = []
    for index, heading in enumerate(headings):
        end = headings[index + 1].start() if index + 1 < len(headings) else len(changelog)
        version = parse(heading.group(1))
        if current < version <= target:
            entries.append((heading.group(1), changelog[heading.end():end].strip()))
    return sorted(entries, key=lambda entry: parse(entry[0]))


def upgrade_notes(entry: str) -> str:
    match = re.search(r"^### Upgrade notes\s*$(.*?)(?=^### |\Z)", entry, re.M | re.S)
    return match.group(1).strip() if match else "- None given."


def notes(kind: Kind, current: tuple, target: tuple, changelog: str) -> str:
    entries = releases_between(changelog, current, target)
    major = " **A major release: read the upgrade notes before merging.**" if target[0] > current[0] else ""
    lines = [f"Moves {kind.repository} from {text(current)} to {text(target)}.{major}", "", "## Upgrade notes", ""]
    for version, entry in entries:
        lines += [f"**{version}**", "", upgrade_notes(entry), ""]
    lines += ["## Changes", ""]
    for version, entry in entries:
        lines += [f"### {version}", "", re.sub(r"^### ", "#### ", entry, flags=re.M), ""]
    if not entries:
        lines += [f"The CHANGELOG has no entries between {text(current)} and {text(target)}.", ""]
    return "\n".join(lines)


def upgrade(kind: Kind, target_text: str, app: Path, source: Path) -> tuple[bool, str]:
    """Rewrites the app for the new version. Returns whether anything changed, and the notes."""
    target = parse(target_text)
    source_version = (source / "VERSION").read_text(encoding="utf-8").strip() if (source / "VERSION").exists() else None
    pbxproj_path = project_file(app)
    pbxproj = pbxproj_path.read_text(encoding="utf-8")
    if kind.name == "template":
        current = parse((app / ".template-version").read_text(encoding="utf-8"))
    else:
        current = parse(pinned_package(pbxproj, kind.url))
    if current == target:
        return False, f"Already on {kind.repository} {text(target)}. Nothing changed."
    if target < current:
        raise UpgradeError(f"{text(target)} is older than the app's {kind.repository} {text(current)}; upgrades only go forward")
    if source_version is not None and parse(source_version) != target:
        raise UpgradeError(f"the {kind.repository} checkout at {source} is {source_version}, not {text(target)}: is there a v{text(target)} tag?")

    pbxproj_path.write_text(set_package(pbxproj, kind.url, text(target)), encoding="utf-8")
    if kind.name == "template":
        (app / ".template-version").write_text(text(target) + "\n", encoding="utf-8")
        for workflow in sorted((app / ".github" / "workflows").glob("*.y*ml")):
            workflow.write_text(set_workflow_refs(workflow.read_text(encoding="utf-8"), text(target)), encoding="utf-8")
    sync_agents(kind, app, source)
    changelog = (source / "CHANGELOG.md").read_text(encoding="utf-8") if (source / "CHANGELOG.md").exists() else ""
    return True, notes(kind, current, target, changelog)


def sync_agents(kind: Kind, app: Path, source: Path) -> None:
    """Rewrites the app's AGENTS.md blocks that this repo owns with the ones in the source checkout."""
    agents = app / "AGENTS.md"
    if agents.exists() and (source / "agents").is_dir():
        blocks = {key: block for key, block in agents_check.blocks_in([source / "agents"]).items() if key.startswith(kind.owner + ":")}
        agents.write_text(agents_check.sync(agents.read_text(encoding="utf-8"), blocks), encoding="utf-8")


def resolve(app: Path, run=subprocess.run) -> None:
    project = project_file(app).parent
    result = run(["xcodebuild", "-resolvePackageDependencies", "-project", str(project)], cwd=app, capture_output=True, text=True)
    if result.returncode != 0:
        raise UpgradeError(f"xcodebuild couldn't resolve the packages:\n{result.stderr or result.stdout}")


def main(argv: list[str] | None = None, run=subprocess.run) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("kind", choices=sorted(KINDS))
    parser.add_argument("version")
    parser.add_argument("--app", type=Path, default=Path.cwd())
    parser.add_argument("--source", type=Path, required=True, help="a checkout of the repo at the new version")
    parser.add_argument("--notes", type=Path, help="write the PR description here")
    parser.add_argument("--resolve", action="store_true", help="update Package.resolved with xcodebuild")
    parser.add_argument("--source-as-package", action="store_true", help="build against the --source checkout (CI)")
    args = parser.parse_args(argv)
    app, source = args.app.resolve(), args.source.resolve()
    try:
        changed, message = upgrade(KINDS[args.kind], args.version, app, source)
        if args.source_as_package:
            # The app builds against the checkout, which may be ahead of its VERSION, so it takes the checkout's rules too.
            sync_agents(KINDS[args.kind], app, source)
            pbxproj = project_file(app)
            pbxproj.write_text(use_local_package(pbxproj.read_text(encoding="utf-8"), KINDS[args.kind].url,
                                                 os.path.relpath(source, app)), encoding="utf-8")
        if (changed or args.source_as_package) and args.resolve:
            resolve(app, run)
    except UpgradeError as error:
        print(error, file=sys.stderr)
        return 1
    print(message)
    if changed and args.notes:
        args.notes.parent.mkdir(parents=True, exist_ok=True)
        args.notes.write_text(message, encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
