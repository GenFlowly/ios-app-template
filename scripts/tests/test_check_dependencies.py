import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import check_dependencies as cd  # noqa: E402

RULES = {
    "system": ["Foundation", "OSLog"],
    "modules": {"Core": [], "Adapter": ["Core", "Sentry"], "CoreTests": ["Core"]},
}

PACKAGE = {
    "targets": [
        {"name": "Core", "type": "regular"},
        {"name": "Adapter", "type": "regular", "path": "Custom/Adapter"},
        {"name": "CoreTests", "type": "test"},
        {"name": "Plugin", "type": "plugin"},
    ]
}


class ImportParsingTests(unittest.TestCase):
    def test_reads_every_import_form(self):
        source = "\n".join([
            "import Foundation",
            "@testable import Core",
            "@_exported import Sentry",
            "@preconcurrency import OSLog",
            "public import SwiftUI",
            "import struct UIKit.CGFloat",
            "  internal import Combine",
            "// import Hidden",
            "let important = 1",
        ])
        self.assertEqual(
            cd.imports_in(source),
            [(1, "Foundation"), (2, "Core"), (3, "Sentry"), (4, "OSLog"), (5, "SwiftUI"), (6, "UIKit"), (7, "Combine")],
        )


class CheckTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.write("Sources/Core/Core.swift", "import Foundation\n")
        self.write("Custom/Adapter/Adapter.swift", "import Core\nimport Sentry\n")
        self.write("Tests/CoreTests/CoreTests.swift", "import Testing\n@testable import Core\n")
        self.rules = json.loads(json.dumps(RULES))
        self.rules["system"].append("Testing")

    def write(self, relative, text):
        path = self.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def run_check(self):
        return cd.check(cd.targets_of(PACKAGE, self.root), self.rules, self.root)

    def test_a_package_that_follows_the_rules_passes(self):
        self.assertEqual(self.run_check(), ([], []))

    def test_a_forbidden_import_names_the_file_line_target_and_module(self):
        self.write("Sources/Core/Leak.swift", "import Foundation\n\nimport Sentry\n")
        violations, missing = self.run_check()
        self.assertEqual(missing, [])
        self.assertEqual(len(violations), 1)
        message = str(violations[0])
        self.assertIn("Sources/Core/Leak.swift:3", message)
        self.assertIn("Core imports Sentry", message)
        self.assertIn("Apple frameworks only", message)

    def test_the_message_lists_what_is_allowed(self):
        self.write("Custom/Adapter/More.swift", "import Alamofire\n")
        violations, _ = self.run_check()
        self.assertIn("allowed: Core, Sentry", str(violations[0]))

    def test_a_target_without_a_row_is_reported(self):
        del self.rules["modules"]["CoreTests"]
        violations, missing = self.run_check()
        self.assertEqual(missing, ["CoreTests"])
        self.assertEqual(violations, [])

    def test_plugins_are_not_checked(self):
        names = [target.name for target in cd.targets_of(PACKAGE, self.root)]
        self.assertEqual(names, ["Core", "Adapter", "CoreTests"])


class MainTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        (self.root / "Sources/Core").mkdir(parents=True)
        (self.root / "Sources/Core/Core.swift").write_text("import Foundation\n", encoding="utf-8")
        (self.root / "dependencies.json").write_text(json.dumps({"system": ["Foundation"], "modules": {"Core": []}}), encoding="utf-8")
        self.dump = self.root / "dump.json"
        self.dump.write_text(json.dumps({"targets": [{"name": "Core", "type": "regular"}]}), encoding="utf-8")

    def run_main(self, *extra):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = cd.main(["--package-dir", str(self.root), "--dump", str(self.dump), *extra])
        return code, out.getvalue(), err.getvalue()

    def test_passes_and_says_so(self):
        code, out, _ = self.run_main()
        self.assertEqual(code, 0)
        self.assertIn("Dependencies OK: 1 targets", out)

    def test_fails_on_a_forbidden_import(self):
        (self.root / "Sources/Core/Core.swift").write_text("import Sentry\n", encoding="utf-8")
        code, _, err = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("Core imports Sentry", err)

    def test_fails_on_a_target_without_a_row(self):
        (self.root / "dependencies.json").write_text(json.dumps({"system": [], "modules": {}}), encoding="utf-8")
        code, _, err = self.run_main()
        self.assertEqual(code, 1)
        self.assertIn("Core has no row in dependencies.json", err)

    def test_reads_rules_from_another_file(self):
        rules = self.root / "other.json"
        rules.write_text(json.dumps({"system": [], "modules": {"Core": []}}), encoding="utf-8")
        code, _, err = self.run_main("--rules", str(rules))
        self.assertEqual(code, 1)
        self.assertIn("Core imports Foundation", err)

    def test_runs_swift_package_dump_package_without_a_dump_file(self):
        completed = mock.Mock(stdout=self.dump.read_text(encoding="utf-8"))
        with mock.patch.object(cd.subprocess, "run", return_value=completed) as run:
            package = cd.dump_package(self.root)
        run.assert_called_once()
        self.assertEqual(run.call_args.args[0], ["swift", "package", "dump-package"])
        self.assertEqual(package["targets"][0]["name"], "Core")


if __name__ == "__main__":
    unittest.main()
