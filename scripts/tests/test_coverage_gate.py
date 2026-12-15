import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import coverage_gate as cg  # noqa: E402

ROOT = Path("/repo")
PREVIEW = "static $s4Core0019Viewswift_DJEEdfMX23_0_33_AFBB3B27A1713A54EBB89AC6E059CB9BLl7PreviewfMf_15PreviewRegistryfMu_.makePreview()"
SECOND_PREVIEW_CLOSURE = "closure #1 in static $s4Core0019Viewswift_DJEEdfMX32_0_33_AFBB3B27A1713A54EBB89AC6E059CB9BLl7PreviewfMf0_15PreviewRegistryfMu_.makePreview()"


def function(name, covered, executable):
    return {"name": name, "coveredLines": covered, "executableLines": executable, "lineNumber": 1, "executionCount": 1}


def source(path, covered, executable, functions=None):
    return {
        "name": Path(path).name,
        "path": str(ROOT / path),
        "coveredLines": covered,
        "executableLines": executable,
        "functions": functions if functions is not None else [function("f()", covered, executable)],
    }


def target(name, *files):
    return {
        "name": name,
        "buildProductPath": f"/build/{name}",
        "coveredLines": sum(f["coveredLines"] for f in files),
        "executableLines": sum(f["executableLines"] for f in files),
        "files": list(files),
    }


def report(*targets):
    return {"targets": list(targets)}


class EvaluateTests(unittest.TestCase):
    def test_a_target_at_the_threshold_passes(self):
        gate = cg.evaluate(report(target("Core", source("Sources/Core/A.swift", 85, 100))), 85, ["Core"])
        self.assertEqual(gate.failures, [])
        self.assertEqual(cg.describe(gate.results[0], 85), "85.00% (85/100 lines)")

    def test_a_target_just_under_the_threshold_fails(self):
        gate = cg.evaluate(report(target("Core", source("Sources/Core/A.swift", 8499, 10000))), 85, ["Core"])
        self.assertEqual([result.name for result in gate.failures], ["Core"])
        self.assertEqual(cg.describe(gate.results[0], 85), "84.99% (8499/10000 lines), under 85%")

    def test_a_target_with_no_executable_lines_is_not_applicable(self):
        gate = cg.evaluate(report(target("Constants")), 85, ["Constants"])
        self.assertEqual(gate.failures, [])
        self.assertEqual(cg.describe(gate.results[0], 85), "n/a (no executable lines)")

    def test_a_target_missing_from_the_report_fails(self):
        gate = cg.evaluate(report(target("Core", source("Sources/Core/A.swift", 1, 1)), target("CoreTests")), 85, ["Core", "Renamed"])
        self.assertEqual([result.name for result in gate.failures], ["Renamed"])
        self.assertTrue(gate.failures[0].missing)
        self.assertEqual(gate.available, ("Core", "CoreTests"))
        self.assertEqual(cg.describe(gate.failures[0], 85), "missing from the report")

    def test_targets_that_are_not_gated_are_ignored(self):
        gate = cg.evaluate(report(target("Core", source("Sources/Core/A.swift", 9, 10)), target("CoreTests", source("Tests/T.swift", 0, 50))), 85, ["Core"])
        self.assertEqual([result.name for result in gate.results], ["Core"])
        self.assertEqual(gate.failures, [])

    def test_preview_expansions_come_off_their_file(self):
        functions = [
            function("ItemView.body.getter", 3, 3),
            function("ItemModel.title.getter", 2, 4),
            function(PREVIEW, 0, 1),
            function(SECOND_PREVIEW_CLOSURE, 0, 6),
        ]
        gate = cg.evaluate(report(target("App.app", source("App/ItemView.swift", 5, 14, functions))), 85, ["App.app"])
        result = gate.results[0]
        self.assertEqual((result.covered, result.executable), (5, 7))
        self.assertEqual(result.files[0].executable, 7)

    def test_only_preview_expansions_come_off(self):
        functions = [function("PreviewCard.body.getter", 0, 4), function("makePreviewRegistry()", 0, 2), function("covered()", 6, 6)]
        gate = cg.evaluate(report(target("App.app", source("App/Card.swift", 6, 12, functions))), 85, ["App.app"])
        self.assertEqual((gate.results[0].covered, gate.results[0].executable), (6, 12))

    def test_a_target_listed_twice_keeps_each_files_best_figure(self):
        first = target("Kit", source("Sources/Kit/A.swift", 2, 10), source("Sources/Kit/B.swift", 5, 5))
        second = target("Kit", source("Sources/Kit/A.swift", 9, 10))
        result = cg.evaluate(report(first, second), 85, ["Kit"]).results[0]
        self.assertEqual((result.covered, result.executable), (14, 15))

    def test_a_file_without_a_path_uses_its_name(self):
        record = source("Sources/Core/A.swift", 1, 1)
        del record["path"]
        self.assertEqual(cg.file_coverage(record).path, "A.swift")


class MessageTests(unittest.TestCase):
    def setUp(self):
        files = [source(f"Sources/Kit/File{index}.swift", index, 10) for index in range(7)]
        files.append(source("Sources/Kit/Empty.swift", 0, 0))
        files.append(source("Sources/Kit/Full.swift", 100, 100))
        self.gate = cg.evaluate(report(target("Kit", *files), target("Other", source("Sources/Other/O.swift", 1, 1))), 85, ["Kit", "Other", "Gone"])

    def test_the_least_covered_files_come_first_and_stop_at_five(self):
        names = [Path(f.path).name for f in cg.least_covered(self.gate.results[0])]
        self.assertEqual(names, ["File0.swift", "File1.swift", "File2.swift", "File3.swift", "File4.swift"])

    def test_ties_go_to_the_file_missing_more_lines(self):
        result = cg.target_result("Kit", [target("Kit", source("Sources/Kit/Small.swift", 1, 2), source("Sources/Kit/Big.swift", 5, 10))])
        self.assertEqual([Path(f.path).name for f in cg.least_covered(result)], ["Big.swift", "Small.swift"])

    def test_errors_name_the_target_and_its_files(self):
        kit, gone = cg.errors(self.gate, ROOT)
        self.assertIn("Kit is at 71.17% (121/170 lines), under 85%", kit)
        self.assertIn("under 85%", kit)
        self.assertIn("Sources/Kit/File0.swift 0.00%", kit)
        self.assertNotIn(str(ROOT), kit)
        self.assertIn("Gone is in coverage.json but not in the coverage report", gone)
        self.assertIn("Targets in the report: Kit, Other", gone)

    def test_an_empty_report_says_so(self):
        (message,) = cg.errors(cg.evaluate(report(), 85, ["Gone"]), ROOT)
        self.assertIn("Targets in the report: none", message)

    def test_the_summary_has_every_target_and_the_failing_ones_files(self):
        gate = cg.evaluate(report(target("Kit", source("Sources/Kit/A.swift", 1, 10)), target("Ok", source("Sources/Ok/B.swift", 9, 10)), target("Empty")), 85, ["Kit", "Ok", "Empty", "Gone"])
        text = cg.markdown(gate, ROOT)
        self.assertIn("### Line coverage, 85% per target", text)
        self.assertIn("| Kit | 1 / 10 | 10.00% | Fail: under 85% |", text)
        self.assertIn("| Ok | 9 / 10 | 90.00% | Pass |", text)
        self.assertIn("| Empty | 0 / 0 | n/a | Pass |", text)
        self.assertIn("| Gone | | | Fail: missing from the report |", text)
        self.assertIn("#### Kit: least-covered files", text)
        self.assertIn("| `Sources/Kit/A.swift` | 1 / 10 | 10.00% |", text)
        self.assertNotIn("#### Ok", text)
        self.assertNotIn("#### Gone", text)

    def test_paths_outside_the_root_stay_absolute(self):
        self.assertEqual(cg.display_path("/elsewhere/A.swift", ROOT), "/elsewhere/A.swift")
        self.assertEqual(cg.display_path("/repo/Sources/A.swift", ROOT), "Sources/A.swift")


class ConfigTests(unittest.TestCase):
    def setUp(self):
        self.path = Path(tempfile.mkdtemp()) / "coverage.json"

    def load(self, value):
        self.path.write_text(value if isinstance(value, str) else json.dumps(value), encoding="utf-8")
        return cg.load_config(self.path)

    def test_reads_the_threshold_and_targets(self):
        self.assertEqual(self.load({"threshold": 85, "targets": ["A", "B.app"]}), (85.0, ["A", "B.app"]))

    def test_rejects_a_bad_threshold(self):
        for threshold in (0, 101, "85", True, None):
            with self.subTest(threshold=threshold), self.assertRaisesRegex(cg.ConfigError, "threshold"):
                self.load({"threshold": threshold, "targets": ["A"]})

    def test_rejects_bad_targets(self):
        for targets in ([], "A", [""], [1], None):
            with self.subTest(targets=targets), self.assertRaisesRegex(cg.ConfigError, "targets"):
                self.load({"threshold": 85, "targets": targets})

    def test_rejects_a_file_that_is_not_an_object(self):
        with self.assertRaisesRegex(cg.ConfigError, "threshold"):
            self.load([85])

    def test_rejects_broken_json_and_a_missing_file(self):
        with self.assertRaises(cg.ConfigError):
            self.load("{")
        with self.assertRaises(cg.ConfigError):
            cg.load_config(self.path.with_name("absent.json"))


class MainTests(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.config = self.dir / "coverage.json"
        self.config.write_text(json.dumps({"threshold": 85, "targets": ["Kit"]}), encoding="utf-8")
        self.report = self.dir / "report.json"
        self.write_report(9, 10)
        environment = mock.patch.dict(os.environ, {}, clear=False)
        environment.start()
        self.addCleanup(environment.stop)
        os.environ.pop("GITHUB_STEP_SUMMARY", None)

    def write_report(self, covered, executable):
        self.report.write_text(json.dumps(report(target("Kit", source("Sources/Kit/A.swift", covered, executable)))), encoding="utf-8")

    def run_main(self, *extra):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = cg.main(["build/tests.xcresult", "--config", str(self.config), *extra])
        return code, out.getvalue(), err.getvalue()

    def test_passes_and_says_so(self):
        code, out, err = self.run_main("--report", str(self.report))
        self.assertEqual(code, 0)
        self.assertIn("Kit: 90.00% (9/10 lines)", out)
        self.assertIn("Coverage OK: 1 targets at 85% or more", out)
        self.assertEqual(err, "")

    def test_fails_under_the_threshold_with_an_error_annotation(self):
        self.write_report(84, 100)
        code, out, err = self.run_main("--report", str(self.report))
        self.assertEqual(code, 1)
        self.assertIn("Kit: 84.00% (84/100 lines), under 85%", out)
        self.assertIn("::error::Kit is at 84.00%", err)
        self.assertIn("A.swift 84.00%", err)

    def test_writes_the_summary_file(self):
        summary = self.dir / "summary.md"
        self.run_main("--report", str(self.report), "--summary", str(summary))
        self.assertIn("| Kit | 9 / 10 | 90.00% | Pass |", summary.read_text(encoding="utf-8"))

    def test_appends_to_the_github_step_summary(self):
        summary = self.dir / "step-summary.md"
        summary.write_text("earlier step\n", encoding="utf-8")
        os.environ["GITHUB_STEP_SUMMARY"] = str(summary)
        self.run_main("--report", str(self.report))
        text = summary.read_text(encoding="utf-8")
        self.assertTrue(text.startswith("earlier step\n"))
        self.assertIn("| Kit | 9 / 10 | 90.00% | Pass |", text)

    def test_writes_no_summary_without_a_destination(self):
        with mock.patch.object(cg, "open", create=True) as opened:
            self.run_main("--report", str(self.report))
        opened.assert_not_called()

    def test_runs_xccov_on_the_xcresult(self):
        completed = mock.Mock(returncode=0, stdout=self.report.read_text(encoding="utf-8"), stderr="")
        with mock.patch.object(cg.subprocess, "run", return_value=completed) as run:
            code, _, _ = self.run_main()
        self.assertEqual(code, 0)
        self.assertEqual(run.call_args.args[0], ["xcrun", "xccov", "view", "--report", "--json", "build/tests.xcresult"])

    def test_an_xcresult_without_coverage_fails(self):
        completed = mock.Mock(returncode=1, stdout="", stderr="No coverage data in result bundle")
        with mock.patch.object(cg.subprocess, "run", return_value=completed):
            code, _, err = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("::error::xccov could not read build/tests.xcresult: No coverage data in result bundle", err)

    def test_a_broken_report_or_config_fails(self):
        self.report.write_text("not json", encoding="utf-8")
        code, _, err = self.run_main("--report", str(self.report))
        self.assertEqual(code, 1)
        self.assertIn("::error::", err)
        self.config.write_text("{}", encoding="utf-8")
        code, _, err = self.run_main("--report", str(self.report))
        self.assertEqual(code, 1)
        self.assertIn("threshold", err)


if __name__ == "__main__":
    unittest.main()
