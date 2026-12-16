import contextlib
import io
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import upgrade_template as up  # noqa: E402


def package(url, version, kind="exactVersion"):
    return f'''		AAAA /* XCRemoteSwiftPackageReference */ = {{
			isa = XCRemoteSwiftPackageReference;
			repositoryURL = "{url}";
			requirement = {{
				kind = {kind};
				version = "{version}";
			}};
		}};
'''


PBXPROJ = package(up.KINDS["template"].url, "1.0.0") + package(up.KINDS["components"].url, "2.0.0")
APP_SECTION = "# Example\n\n## This app\n\n- **Purpose:** keeps a list.\n\n"
OLD_TRANSLATIONS = "<!-- template:translations:start -->\nOld rules.\n<!-- template:translations:end -->"
OLD_THEME = "<!-- ios-components:theme:start -->\nOld theme.\n<!-- ios-components:theme:end -->"
NEW_TRANSLATIONS = "<!-- template:translations:start -->\nNew rules.\n<!-- template:translations:end -->"
NEW_THEME = "<!-- ios-components:theme:start -->\nNew theme.\n<!-- ios-components:theme:end -->"
WORKFLOW = """jobs:
  ios:
    uses: GenFlowly/ios-app-template/.github/workflows/ios.yml@v1.0.0
  other:
    uses: actions/checkout@v4
"""
CHANGELOG = """# Changelog

## Unreleased

### Added
- Next.

## 2.0.0 (2027-03-01)

### Changed
- `AppLog` takes a category enum.

### Upgrade notes
- Replace `AppLog(category: "x")` with `AppLog(.x)`.

## v1.1.0

### Added
- A thing.

### Upgrade notes
- None.

## 1.0.1

### Fixed
- A bug.

## 1.0.0

### Added
- First.
"""


class Fixture:
    def __init__(self, source_version="1.0.1", kind="template"):
        self.root = Path(tempfile.mkdtemp())
        self.app = self.root / "app"
        (self.app / "Example.xcodeproj").mkdir(parents=True)
        (self.app / "Example.xcodeproj/project.pbxproj").write_text(PBXPROJ)
        (self.app / ".template-version").write_text("1.0.0\n")
        (self.app / ".github/workflows").mkdir(parents=True)
        (self.app / ".github/workflows/ci.yml").write_text(WORKFLOW)
        (self.app / "AGENTS.md").write_text(APP_SECTION + OLD_TRANSLATIONS + "\n\n" + OLD_THEME + "\n")
        self.source = self.root / "source"
        (self.source / "agents").mkdir(parents=True)
        (self.source / "VERSION").write_text(source_version + "\n")
        (self.source / "CHANGELOG.md").write_text(CHANGELOG)
        block = NEW_TRANSLATIONS if kind == "template" else NEW_THEME
        (self.source / "agents/block.md").write_text(block + "\n")

    def run(self, *args, run=None):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = up.main([*args, "--app", str(self.app), "--source", str(self.source)], run=run or subprocess.run)
        return code, out.getvalue(), err.getvalue()

    def read(self, relative):
        return (self.app / relative).read_text()


class TemplateUpgradeTests(unittest.TestCase):
    def test_a_patch_moves_every_pin_and_only_the_templates_block(self):
        fixture = Fixture("1.0.1")
        notes = fixture.root / "notes.md"
        code, out, _ = fixture.run("template", "1.0.1", "--notes", str(notes))
        self.assertEqual(code, 0)
        self.assertEqual(fixture.read(".template-version"), "1.0.1\n")
        self.assertIn("ios.yml@v1.0.1", fixture.read(".github/workflows/ci.yml"))
        self.assertIn("actions/checkout@v4", fixture.read(".github/workflows/ci.yml"))
        pbxproj = fixture.read("Example.xcodeproj/project.pbxproj")
        self.assertIn('version = "1.0.1";', pbxproj)
        self.assertIn('version = "2.0.0";', pbxproj)
        self.assertEqual(fixture.read("AGENTS.md"), APP_SECTION + NEW_TRANSLATIONS + "\n\n" + OLD_THEME + "\n")
        self.assertIn("from 1.0.0 to 1.0.1", out)
        self.assertIn("### 1.0.1", out)
        self.assertIn("- None given.", out)
        self.assertEqual(notes.read_text().strip(), out.strip())

    def test_a_minor_lists_every_release_it_passes(self):
        fixture = Fixture("1.1.0")
        code, out, _ = fixture.run("template", "v1.1.0")
        self.assertEqual(code, 0)
        self.assertLess(out.index("### 1.0.1"), out.index("### v1.1.0") if "### v1.1.0" in out else out.index("### 1.1.0"))
        self.assertNotIn("2.0.0", out)
        self.assertNotIn("major", out)

    def test_a_major_says_so_and_puts_its_upgrade_notes_first(self):
        fixture = Fixture("2.0.0")
        code, out, _ = fixture.run("template", "2.0.0")
        self.assertEqual(code, 0)
        self.assertIn("A major release: read the upgrade notes before merging.", out)
        self.assertLess(out.index("Replace `AppLog(category:"), out.index("## Changes"))
        self.assertIn("#### Upgrade notes", out)

    def test_an_app_already_on_the_version_changes_nothing(self):
        fixture = Fixture("1.0.0")
        before = fixture.read("AGENTS.md")
        notes = fixture.root / "notes.md"
        code, out, _ = fixture.run("template", "1.0.0", "--notes", str(notes), "--resolve")
        self.assertEqual(code, 0)
        self.assertIn("Already on ios-app-template 1.0.0", out)
        self.assertEqual(fixture.read("AGENTS.md"), before)
        self.assertFalse(notes.exists())

    def test_a_version_with_no_release_stops_before_changing_anything(self):
        fixture = Fixture("1.0.1")
        code, _, err = fixture.run("template", "1.9.9")
        self.assertEqual(code, 1)
        self.assertIn("is 1.0.1, not 1.9.9: is there a v1.9.9 tag?", err)
        self.assertEqual(fixture.read(".template-version"), "1.0.0\n")

    def test_going_back_and_bad_versions_are_refused(self):
        fixture = Fixture("0.9.0")
        self.assertIn("upgrades only go forward", fixture.run("template", "0.9.0")[2])
        self.assertIn("isn't a version", fixture.run("template", "latest")[2])

    def test_resolve_runs_xcodebuild_and_reports_its_failure(self):
        calls = []

        def ok(command, **kwargs):
            calls.append(command)
            return subprocess.CompletedProcess(command, 0, "", "")

        fixture = Fixture("1.0.1")
        self.assertEqual(fixture.run("template", "1.0.1", "--resolve", run=ok)[0], 0)
        self.assertEqual(calls[0][:2], ["xcodebuild", "-resolvePackageDependencies"])

        def broken(command, **kwargs):
            return subprocess.CompletedProcess(command, 74, "", "no such tag")

        code, _, err = Fixture("1.0.1").run("template", "1.0.1", "--resolve", run=broken)
        self.assertEqual(code, 1)
        self.assertIn("no such tag", err)


class ComponentsUpgradeTests(unittest.TestCase):
    def test_moves_only_the_library_pin_and_block(self):
        fixture = Fixture("2.1.0", kind="components")
        code, out, _ = fixture.run("components", "2.1.0")
        self.assertEqual(code, 0)
        pbxproj = fixture.read("Example.xcodeproj/project.pbxproj")
        self.assertIn('version = "1.0.0";', pbxproj)
        self.assertIn('version = "2.1.0";', pbxproj)
        self.assertEqual(fixture.read(".template-version"), "1.0.0\n")
        self.assertIn("ios.yml@v1.0.0", fixture.read(".github/workflows/ci.yml"))
        self.assertEqual(fixture.read("AGENTS.md"), APP_SECTION + OLD_TRANSLATIONS + "\n\n" + NEW_THEME + "\n")
        self.assertIn("The CHANGELOG has no entries between 2.0.0 and 2.1.0.", out)


class SourceAsPackageTests(unittest.TestCase):
    def test_the_package_becomes_the_source_checkout_even_when_the_version_is_the_same(self):
        fixture = Fixture("1.0.0")
        code, out, _ = fixture.run("template", "1.0.0", "--source-as-package")
        self.assertEqual(code, 0)
        self.assertIn("Already on", out)
        pbxproj = fixture.read("Example.xcodeproj/project.pbxproj")
        self.assertIn('AAAA /* XCLocalSwiftPackageReference "../source" */ = {', pbxproj)
        self.assertIn('relativePath = "../source";', pbxproj)
        self.assertNotIn(up.KINDS["template"].url, pbxproj)
        self.assertIn(up.KINDS["components"].url, pbxproj)
        self.assertEqual(fixture.read("AGENTS.md"), APP_SECTION + NEW_TRANSLATIONS + "\n\n" + OLD_THEME + "\n")

    def test_a_project_without_the_package_is_named(self):
        fixture = Fixture("1.0.1")
        (fixture.app / "Example.xcodeproj/project.pbxproj").write_text(package(up.KINDS["components"].url, "2.0.0"))
        (fixture.app / ".template-version").write_text("1.0.1\n")
        self.assertIn("has no package https://github.com/GenFlowly/ios-app-template.git",
                      fixture.run("template", "1.0.1", "--source-as-package")[2])


class ProjectTests(unittest.TestCase):
    def test_project_problems_are_named(self):
        fixture = Fixture("1.0.1")
        (fixture.app / "Example.xcodeproj/project.pbxproj").write_text(package(up.KINDS["template"].url, "1.0.0"))
        self.assertIn("has no package https://github.com/GenFlowly/ios-components.git", fixture.run("components", "2.1.0")[2])
        (fixture.app / "Example.xcodeproj/project.pbxproj").write_text(package(up.KINDS["components"].url, "2.0.0", kind="upToNextMajorVersion"))
        self.assertIn("isn't pinned to an exact version", fixture.run("components", "2.1.0")[2])
        (fixture.app / "Other.xcodeproj").mkdir()
        (fixture.app / "Other.xcodeproj/project.pbxproj").write_text("")
        self.assertIn("exactly one .xcodeproj", fixture.run("template", "1.0.1")[2])


if __name__ == "__main__":
    unittest.main()
