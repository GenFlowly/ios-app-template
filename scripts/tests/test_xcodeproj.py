import contextlib
import io
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import xcodeproj  # noqa: E402


def spec(root, **extra):
    return {
        "name": "Hello", "output_dir": str(root), "bundle_id": "com.example.hello", "team_id": "ABCDE12345",
        "regions": ["en", "ar", "Base"],
        "xcconfigs": {"Debug": "BuildSettings/Debug.xcconfig", "Release": "BuildSettings/Release.xcconfig"},
        "app_settings": {"INFOPLIST_KEY_CFBundleDisplayName": "Hello World"},
        "packages": [
            {"name": "Local", "path": "../lib", "products": {"Hello": ["Core"], "HelloTests": ["CoreTests"]}},
            {"name": "Remote", "url": "https://example.com/r.git", "version": "1.2.3", "products": {"HelloUITests": ["UIKitHelpers"]}},
        ],
        **extra,
    }


class QuotingTests(unittest.TestCase):
    def test_simple_words_stay_bare_and_everything_else_is_quoted(self):
        self.assertEqual(xcodeproj.q("YES"), "YES")
        self.assertEqual(xcodeproj.q("com.example/a_b"), "com.example/a_b")
        self.assertEqual(xcodeproj.q("18.0"), '"18.0"')
        self.assertEqual(xcodeproj.q("$(TARGET_NAME)"), '"$(TARGET_NAME)"')
        self.assertEqual(xcodeproj.q('say "hi"'), '"say \\"hi\\""')
        self.assertEqual(xcodeproj.q("a\\b"), '"a\\\\b"')
        self.assertEqual(xcodeproj.q(""), '""')

    def test_settings_lists_are_written_in_parentheses(self):
        block = xcodeproj.settings_block({"B": ["x", "$(inherited)"], "A": "1"})
        self.assertEqual(block.splitlines(), ['\t\t\t\tA = "1";', '\t\t\t\tB = (x, "$(inherited)");'])


class GenerateTests(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())

    def test_writes_project_scheme_workspace_and_test_plan(self):
        ids = xcodeproj.generate(spec(self.root))
        pbxproj = (self.root / "Hello.xcodeproj/project.pbxproj").read_text()
        for expected in ["objectVersion = 77;", "PBXFileSystemSynchronizedRootGroup", "path = Hello;", "path = HelloTests;",
                         "XCLocalSwiftPackageReference", 'relativePath = ../lib;', "XCRemoteSwiftPackageReference",
                         'repositoryURL = "https://example.com/r.git";', "kind = exactVersion;", 'version = "1.2.3";',
                         "productName = Core;", "productName = UIKitHelpers;", "baseConfigurationReference",
                         "PRODUCT_BUNDLE_IDENTIFIER = com.example.hello;", "PRODUCT_BUNDLE_IDENTIFIER = com.example.hello.tests;",
                         'INFOPLIST_KEY_CFBundleDisplayName = "Hello World";', "DEVELOPMENT_TEAM = ABCDE12345;", "ar,"]:
            self.assertIn(expected, pbxproj)
        self.assertEqual(set(ids["targets"]), {"Hello", "HelloTests", "HelloUITests"})
        scheme = (self.root / "Hello.xcodeproj/xcshareddata/xcschemes/Hello.xcscheme").read_text()
        self.assertIn('reference = "container:Hello.xctestplan"', scheme)
        self.assertIn(ids["targets"]["Hello"], scheme)
        self.assertTrue((self.root / "Hello.xcodeproj/project.xcworkspace/contents.xcworkspacedata").exists())
        plan = json.loads((self.root / "Hello.xctestplan").read_text())
        self.assertTrue(plan["defaultOptions"]["codeCoverage"])
        self.assertEqual([t["target"]["name"] for t in plan["testTargets"]], ["HelloTests", "HelloUITests"])

    def test_the_same_spec_writes_the_same_project(self):
        xcodeproj.generate(spec(self.root))
        first = (self.root / "Hello.xcodeproj/project.pbxproj").read_text()
        xcodeproj.generate(spec(self.root))
        self.assertEqual(first, (self.root / "Hello.xcodeproj/project.pbxproj").read_text())

    def test_a_project_without_packages_or_xcconfigs(self):
        bare = {"name": "Bare", "output_dir": str(self.root), "bundle_id": "com.example.bare"}
        xcodeproj.generate(bare)
        pbxproj = (self.root / "Bare.xcodeproj/project.pbxproj").read_text()
        self.assertNotIn("packageReferences", pbxproj)
        self.assertNotIn("baseConfigurationReference", pbxproj)
        self.assertNotIn("DEVELOPMENT_TEAM", pbxproj)

    def test_package_test_targets_join_the_test_plan(self):
        xcodeproj.generate(spec(self.root, package_test_targets=[{"path": "..", "name": "CoreTests"}]))
        plan = json.loads((self.root / "Hello.xctestplan").read_text())
        self.assertEqual(plan["testTargets"][0]["target"], {"containerPath": "container:..", "identifier": "CoreTests", "name": "CoreTests"})

    @unittest.skipUnless(shutil.which("plutil"), "plutil is macOS only")
    def test_xcode_can_read_the_project(self):
        xcodeproj.generate(spec(self.root))
        result = subprocess.run(["plutil", "-lint", str(self.root / "Hello.xcodeproj/project.pbxproj")], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class CommandLineTests(unittest.TestCase):
    def test_reads_a_spec_relative_to_its_folder(self):
        root = Path(tempfile.mkdtemp())
        (root / "app").mkdir()
        data = spec(root)
        data["output_dir"] = "."
        (root / "app/project.json").write_text(json.dumps(data))
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            self.assertEqual(xcodeproj.main([str(root / "app/project.json")]), 0)
        self.assertTrue((root / "app/Hello.xcodeproj/project.pbxproj").exists())
        self.assertIn("HelloTests", out.getvalue())

    def test_without_a_spec_prints_usage(self):
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(xcodeproj.main([]), 2)
        self.assertIn("xcodeproj.py spec.json", err.getvalue())


if __name__ == "__main__":
    unittest.main()
