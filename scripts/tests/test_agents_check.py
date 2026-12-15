import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import agents_check as ac  # noqa: E402

PROJECT = "<!-- template:project:start -->\n## Project\nRules.\n<!-- template:project:end -->"
THEME = "<!-- ios-components:theme:start -->\n## Theme\nRoles.\n<!-- ios-components:theme:end -->"
APP = "# Hello\n\n## This app\n\n- **Purpose:** A journal.\n"


class Folders:
    def __init__(self):
        self.root = Path(tempfile.mkdtemp())
        (self.root / "template").mkdir()
        (self.root / "library").mkdir()
        (self.root / "template/project.md").write_text(PROJECT + "\n")
        (self.root / "library/theme.md").write_text(THEME + "\n")
        (self.root / "app").mkdir()
        (self.root / "app/CLAUDE.md").write_text("@AGENTS.md\n")

    def args(self):
        return ["--blocks", str(self.root / "template"), "--blocks", str(self.root / "library")]


class BlockTests(unittest.TestCase):
    def test_reads_every_block_by_owner_and_name(self):
        folders = Folders()
        self.assertEqual(ac.blocks_in([folders.root / "template", folders.root / "library"]), {"template:project": PROJECT, "ios-components:theme": THEME})

    def test_a_file_that_isnt_one_block_is_refused(self):
        folders = Folders()
        (folders.root / "template/bad.md").write_text("no markers")
        with self.assertRaises(ValueError):
            ac.blocks_in([folders.root / "template"])

    def test_the_app_section_is_what_lies_outside_the_blocks(self):
        self.assertEqual(ac.app_section(APP + PROJECT).strip(), APP.strip())


class ProblemTests(unittest.TestCase):
    blocks = {"template:project": PROJECT, "ios-components:theme": THEME}

    def test_a_complete_file_passes(self):
        self.assertEqual(ac.problems(APP + PROJECT + "\n" + THEME, "@AGENTS.md", self.blocks, False), [])

    def test_missing_and_edited_blocks_are_named(self):
        edited = PROJECT.replace("Rules.", "My rules.")
        found = ac.problems(APP + edited, "@AGENTS.md", self.blocks, False)
        self.assertEqual(found, [
            "AGENTS.md's template:project block was edited by hand; run agents_check.py sync to restore it",
            "AGENTS.md lacks the ios-components:theme block",
        ])

    def test_starter_prompts_left_in_the_app_section_fail_unless_allowed(self):
        agents = APP + "- **Voice:** <how it talks>\n" + PROJECT + THEME
        self.assertEqual(ac.problems(agents, "@AGENTS.md", self.blocks, False), ["AGENTS.md's app section still has the prompt <how it talks>"])
        self.assertEqual(ac.problems(agents, "@AGENTS.md", self.blocks, True), [])

    def test_claude_md_must_import_agents_md(self):
        agents = APP + PROJECT + THEME
        self.assertIn("CLAUDE.md doesn't import AGENTS.md (it needs a line `@AGENTS.md`)", ac.problems(agents, None, self.blocks, False))
        self.assertIn("CLAUDE.md doesn't import AGENTS.md (it needs a line `@AGENTS.md`)", ac.problems(agents, "# Claude", self.blocks, False))


class SyncTests(unittest.TestCase):
    def test_rewrites_blocks_adds_missing_ones_and_keeps_the_app_section(self):
        blocks = {"template:project": PROJECT, "ios-components:theme": THEME}
        edited = APP + "\n" + PROJECT.replace("Rules.", "Old rules.") + "\n"
        synced = ac.sync(edited, blocks)
        self.assertTrue(synced.startswith(APP))
        self.assertIn(PROJECT, synced)
        self.assertTrue(synced.rstrip().endswith(THEME))
        self.assertEqual(ac.sync(synced, blocks), synced)


class CommandTests(unittest.TestCase):
    def run_main(self, folders, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ac.main(list(args) + folders.args())
        return code, out.getvalue(), err.getvalue()

    def test_sync_then_check(self):
        folders = Folders()
        agents = folders.root / "app/AGENTS.md"
        agents.write_text(APP)
        code, _, err = self.run_main(folders, "check", str(agents))
        self.assertEqual(code, 1)
        self.assertIn("lacks the template:project block", err)
        code, out, _ = self.run_main(folders, "sync", str(agents))
        self.assertEqual(code, 0)
        self.assertIn("2 blocks, in sync", out)
        code, out, _ = self.run_main(folders, "check", str(agents))
        self.assertEqual(code, 0)
        self.assertIn("AGENTS.md OK: 2 blocks match", out)

    def test_a_check_without_claude_md_and_a_bad_block_folder(self):
        folders = Folders()
        (folders.root / "app/CLAUDE.md").unlink()
        agents = folders.root / "app/AGENTS.md"
        agents.write_text(APP + PROJECT + THEME)
        code, _, err = self.run_main(folders, "check", str(agents))
        self.assertEqual(code, 1)
        self.assertIn("CLAUDE.md doesn't import", err)
        (folders.root / "library/bad.md").write_text("nope")
        code, _, err = self.run_main(folders, "check", str(agents))
        self.assertEqual(code, 1)
        self.assertIn("isn't one block", err)


if __name__ == "__main__":
    unittest.main()
