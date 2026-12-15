import contextlib
import io
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import check_api as ca  # noqa: E402

BREAK_OUTPUT = """Building for debugging...
<unknown>:0: warning: API breakage: func ObservabilityKit.describe() has been removed [#api-digester-breaking-change]
Build complete! (1.96 sec)

No breaking changes detected in ConfigKit

1 breaking change detected in ObservabilityKit:
  \U0001F494 API breakage: func ObservabilityKit.describe() has been removed

No breaking changes detected in SentryAdapter
"""

CLEAN_OUTPUT = """Build complete! (34.63 sec)

No breaking changes detected in ConfigKit

No breaking changes detected in ObservabilityKit
"""


def completed(returncode=0, stdout="", stderr=""):
    return subprocess.CompletedProcess([], returncode, stdout, stderr)


class FakeCommands:
    """Answers each command the check runs, by its first words."""

    def __init__(self, **answers):
        self.answers = {
            "git rev-parse": completed(stdout="false\n"),
            "git describe": completed(stdout="v1.2.0\n"),
            "swift package": completed(stdout=CLEAN_OUTPUT),
        }
        self.answers.update({key.replace("_", " ", 1).replace("_", "-"): value for key, value in answers.items()})
        self.commands = []

    def __call__(self, command, **kwargs):
        self.commands.append(command)
        return self.answers[" ".join(command[:2])]


class ParsingTests(unittest.TestCase):
    def test_each_break_is_listed_once(self):
        self.assertEqual(ca.breaking_changes(BREAK_OUTPUT), ["func ObservabilityKit.describe() has been removed"])

    def test_clean_output_has_no_breaks(self):
        self.assertEqual(ca.breaking_changes(CLEAN_OUTPUT), [])

    def test_several_breaks_keep_their_order(self):
        output = "  API breakage: var A.b has been removed\n  API breakage: func A.c() has return type change\n"
        self.assertEqual(ca.breaking_changes(output), ["var A.b has been removed", "func A.c() has return type change"])

    def test_the_major_flag(self):
        for value in ("true", "TRUE", "1", "yes", " true "):
            self.assertTrue(ca.is_major(value), value)
        for value in (None, "", "false", "0", "major"):
            self.assertFalse(ca.is_major(value), value)

    def test_counts_read_naturally(self):
        self.assertEqual(ca.counted(["a"]), "1 breaking change")
        self.assertEqual(ca.counted(["a", "b"]), "2 breaking changes")


class LastReleaseTests(unittest.TestCase):
    def last_release(self, fake):
        with mock.patch.object(ca.subprocess, "run", side_effect=fake):
            return ca.last_release(Path("/repo"))

    def test_finds_the_newest_release_tag_reachable_from_head(self):
        fake = FakeCommands()
        self.assertEqual(self.last_release(fake), "v1.2.0")
        self.assertEqual(fake.commands[1], ["git", "describe", "--tags", "--abbrev=0", "--match", "v[0-9]*"])

    def test_no_tags_at_all(self):
        fake = FakeCommands(git_describe=completed(128, stderr="fatal: No names found, cannot describe anything.\n"))
        self.assertIsNone(self.last_release(fake))

    def test_no_tag_reachable_from_head(self):
        fake = FakeCommands(git_describe=completed(128, stderr="fatal: No tags can describe 'f394d0f'.\n"))
        self.assertIsNone(self.last_release(fake))

    def test_a_shallow_clone_fails(self):
        fake = FakeCommands(git_rev_parse=completed(stdout="true\n"))
        with self.assertRaisesRegex(ca.CheckError, "fetch-depth: 0"):
            self.last_release(fake)

    def test_outside_a_git_checkout_fails(self):
        fake = FakeCommands(git_rev_parse=completed(128, stderr="fatal: not a git repository\n"))
        with self.assertRaisesRegex(ca.CheckError, "not a git checkout"):
            self.last_release(fake)

    def test_another_git_failure_fails(self):
        fake = FakeCommands(git_describe=completed(128, stderr="fatal: bad object HEAD\n"))
        with self.assertRaisesRegex(ca.CheckError, "bad object HEAD"):
            self.last_release(fake)


class MainTests(unittest.TestCase):
    def setUp(self):
        environment = mock.patch.dict(os.environ, {}, clear=False)
        environment.start()
        self.addCleanup(environment.stop)
        for name in ("MAJOR_LABEL", "GITHUB_STEP_SUMMARY"):
            os.environ.pop(name, None)
        self.summary = Path(tempfile.mkdtemp()) / "summary.md"

    def run_main(self, fake, *extra, major=None):
        if major is not None:
            os.environ["MAJOR_LABEL"] = major
        out, err = io.StringIO(), io.StringIO()
        with mock.patch.object(ca.subprocess, "run", side_effect=fake), contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = ca.main(["--package-dir", "/repo", *extra])
        return code, out.getvalue(), err.getvalue()

    def test_no_release_yet_passes_with_a_notice(self):
        os.environ["GITHUB_STEP_SUMMARY"] = str(self.summary)
        fake = FakeCommands(git_describe=completed(128, stderr="fatal: No names found, cannot describe anything.\n"))
        code, out, _ = self.run_main(fake)
        self.assertEqual(code, 0)
        self.assertIn("::notice::No release tag yet", out)
        self.assertNotIn(["swift"], [command[:1] for command in fake.commands])
        self.assertIn("No release tag yet", self.summary.read_text(encoding="utf-8"))

    def test_no_breaks_pass(self):
        fake = FakeCommands()
        code, out, _ = self.run_main(fake)
        self.assertEqual(code, 0)
        self.assertIn("API check OK: no breaking changes against v1.2.0", out)
        self.assertEqual(fake.commands[-1], ["swift", "package", "diagnose-api-breaking-changes", "v1.2.0"])

    def test_a_break_fails_and_names_it(self):
        os.environ["GITHUB_STEP_SUMMARY"] = str(self.summary)
        fake = FakeCommands(swift_package=completed(1, stdout=BREAK_OUTPUT))
        code, out, err = self.run_main(fake)
        self.assertEqual(code, 1)
        self.assertIn("::error::API breakage against v1.2.0: func ObservabilityKit.describe() has been removed", err)
        self.assertIn("add the `major` label", err)
        self.assertIn("1 breaking change detected in ObservabilityKit", out)
        self.assertIn("Without the `major` label the check fails", self.summary.read_text(encoding="utf-8"))

    def test_a_break_passes_with_the_major_label(self):
        fake = FakeCommands(swift_package=completed(1, stdout=BREAK_OUTPUT))
        code, out, err = self.run_main(fake, major="true")
        self.assertEqual(code, 0)
        self.assertIn("::warning::1 breaking change against v1.2.0, allowed by the major label", out)
        self.assertNotIn("::error::", err)

    def test_the_label_set_to_false_still_fails(self):
        fake = FakeCommands(swift_package=completed(1, stdout=BREAK_OUTPUT))
        code, _, _ = self.run_main(fake, major="false")
        self.assertEqual(code, 1)

    def test_a_tool_failure_fails_even_with_the_major_label(self):
        fake = FakeCommands(swift_package=completed(1, stderr="error: the baseline failed to build\n"))
        code, _, err = self.run_main(fake, major="true")
        self.assertEqual(code, 1)
        self.assertIn("failed (exit 1) without naming a break", err)
        self.assertIn("the baseline failed to build", err)

    def test_an_explicit_baseline_skips_the_tag_lookup(self):
        fake = FakeCommands()
        code, _, _ = self.run_main(fake, "--baseline", "abc123")
        self.assertEqual(code, 0)
        self.assertEqual(fake.commands, [["swift", "package", "diagnose-api-breaking-changes", "abc123"]])

    def test_a_shallow_clone_fails(self):
        code, _, err = self.run_main(FakeCommands(git_rev_parse=completed(stdout="true\n")))
        self.assertEqual(code, 1)
        self.assertIn("::error::This is a shallow clone", err)

    def test_commands_run_in_the_package_directory(self):
        with mock.patch.object(ca.subprocess, "run", return_value=completed(stdout="false\n")) as run:
            ca.run(["git", "status"], Path("/repo"))
        run.assert_called_once_with(["git", "status"], cwd=Path("/repo"), capture_output=True, text=True)


if __name__ == "__main__":
    unittest.main()
