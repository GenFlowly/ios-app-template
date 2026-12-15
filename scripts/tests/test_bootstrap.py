import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import bootstrap  # noqa: E402

PROJECT = {
    "name": "Starter", "output_dir": ".", "bundle_id": "com.genflowly.starter", "team_id": "FQ229A9NBM",
    "app_settings": {"INFOPLIST_KEY_CFBundleDisplayName": "Starter"},
    "packages": [
        {"name": "IOSAppTemplate", "path": "..", "products": {"Starter": ["ConfigKit"], "StarterTests": ["ConfigKit"]}},
        {"name": "IOSComponents", "path": "../.components", "products": {"Starter": ["DesignKit"], "StarterUITests": ["UITestKit"]}},
    ],
}


def fake_template(root: Path) -> Path:
    starter = root / "Starter"
    files = {
        "project.json": json.dumps(PROJECT),
        "Starter/App/StarterApp.swift": "@main struct StarterApp: App {}\n// -starterSeed\n",
        "Starter/Localizable.xcstrings": '{"strings": {"Items": {}}}',
        "StarterTests/StarterTests.swift": "@testable import Starter\n",
        "StarterUITests/StarterUITests.swift": "let id = \"com.genflowly.starter.uitests\"\n",
        "BuildSettings/Debug.xcconfig": "APP_STAGE = local\n",
        "AGENTS.md": "# Starter\n",
        "Starter.xcodeproj/project.pbxproj": "old project",
        "Starter.xctestplan": "{}",
        "Starter/xcuserdata/me.plist": "personal",
        "fastlane/Fastfile": 'APP_SETTINGS = { team_id: "FQ229A9NBM", scheme: "Starter" }\n',
        ".github/workflows/testflight.yml": "uses: GenFlowly/ios-app-template/.github/workflows/ios.yml@TEMPLATE_REF\n",
    }
    for relative, text in files.items():
        path = starter / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)
    (starter / "Starter/Assets.xcassets").mkdir(parents=True)
    (starter / "Starter/Assets.xcassets/icon.png").write_bytes(b"\x89PNG\x00binary")
    (root / "VERSION").write_text("1.4.0\n")
    (root / "COMPONENTS_VERSION").write_text("2.1.0\n")
    return root


class NameTests(unittest.TestCase):
    def test_product_names_come_from_the_display_name(self):
        self.assertEqual(bootstrap.product_name("Hello World"), "HelloWorld")
        self.assertEqual(bootstrap.product_name("hello-world 2"), "HelloWorld2")
        for bad in ["", "  ", "2048", "!!"]:
            with self.assertRaises(bootstrap.BootstrapError):
                bootstrap.product_name(bad)

    def test_renaming_covers_capitalised_lower_case_and_the_bundle_id(self):
        self.assertEqual(bootstrap.rename("StarterApp -starterSeed com.genflowly.starter.tests", "HelloWorld", "com.x.hello"),
                         "HelloWorldApp -helloWorldSeed com.x.hello.tests")


class BootstrapTests(unittest.TestCase):
    def setUp(self):
        self.root = fake_template(Path(tempfile.mkdtemp()))
        self.output = Path(tempfile.mkdtemp()) / "Hello"

    def run_bootstrap(self, *extra, name="Hello World", bundle="com.example.hello", team="ABCDE12345"):
        out, err = io.StringIO(), io.StringIO()
        args = ["--name", name, "--bundle-id", bundle, "--team-id", team, "--output", str(self.output), *extra]
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = bootstrap.main(args, root=self.root)
        return code, out.getvalue(), err.getvalue()

    def all_text(self):
        return {p.relative_to(self.output).as_posix(): p.read_bytes() for p in self.output.rglob("*") if p.is_file()}

    def test_makes_a_renamed_app_with_a_pinned_project(self):
        code, out, _ = self.run_bootstrap()
        self.assertEqual(code, 0)
        files = self.all_text()
        self.assertIn("HelloWorld/App/HelloWorldApp.swift", files)
        self.assertIn(b"@main struct HelloWorldApp", files["HelloWorld/App/HelloWorldApp.swift"])
        self.assertIn(b"-helloWorldSeed", files["HelloWorld/App/HelloWorldApp.swift"])
        self.assertIn(b"com.example.hello.uitests", files["HelloWorldUITests/HelloWorldUITests.swift"])
        self.assertEqual(files["HelloWorld/Assets.xcassets/icon.png"], b"\x89PNG\x00binary")
        self.assertEqual(files[".template-version"], b"1.4.0\n")
        pbxproj = files["HelloWorld.xcodeproj/project.pbxproj"].decode()
        self.assertIn('repositoryURL = "https://github.com/GenFlowly/ios-app-template.git";', pbxproj)
        self.assertIn('version = "1.4.0";', pbxproj)
        self.assertIn('repositoryURL = "https://github.com/GenFlowly/ios-components.git";', pbxproj)
        self.assertIn('version = "2.1.0";', pbxproj)
        self.assertIn('INFOPLIST_KEY_CFBundleDisplayName = "Hello World";', pbxproj)
        self.assertIn("DEVELOPMENT_TEAM = ABCDE12345;", pbxproj)
        self.assertNotIn("old project", pbxproj)
        self.assertEqual(files["fastlane/Fastfile"], b'APP_SETTINGS = { team_id: "ABCDE12345", scheme: "HelloWorld" }\n')
        self.assertEqual(files[".github/workflows/testflight.yml"], b"uses: GenFlowly/ios-app-template/.github/workflows/ios.yml@v1.4.0\n")
        self.assertIn("App Store Connect: create the app", out)
        self.assertIn("com.example.hello", out)

    def test_nothing_in_the_app_still_says_starter(self):
        self.run_bootstrap()
        for path, data in self.all_text().items():
            self.assertNotIn("starter", path.lower(), path)
            self.assertNotIn(b"starter", data.lower(), path)

    def test_personal_and_generated_files_are_not_copied(self):
        self.run_bootstrap()
        files = self.all_text()
        self.assertNotIn("project.json", files)
        self.assertFalse(any("xcuserdata" in path for path in files))

    def test_local_checkouts_replace_the_pinned_releases(self):
        lib = Path(tempfile.mkdtemp())
        code, _, _ = self.run_bootstrap("--local-template", str(self.root), "--local-components", str(lib))
        self.assertEqual(code, 0)
        pbxproj = (self.output / "HelloWorld.xcodeproj/project.pbxproj").read_text()
        self.assertEqual(pbxproj.count("XCLocalSwiftPackageReference \""), 2)
        self.assertNotIn("XCRemoteSwiftPackageReference", pbxproj)

    def test_a_second_run_stops_and_changes_nothing(self):
        self.run_bootstrap()
        before = self.all_text()
        code, _, err = self.run_bootstrap(name="Other")
        self.assertEqual(code, 1)
        self.assertIn("already made from the template", err)
        self.assertEqual(before, self.all_text())

    def test_a_folder_with_files_in_it_is_refused(self):
        self.output.mkdir(parents=True)
        (self.output / "notes.txt").write_text("mine")
        code, _, err = self.run_bootstrap()
        self.assertEqual(code, 1)
        self.assertIn("isn't empty", err)

    def test_bad_names_and_ids_stop_before_anything_is_written(self):
        for kwargs, message in [({"name": "123"}, "needs a letter"), ({"bundle": "hello"}, "isn't a bundle ID"), ({"team": "abc"}, "isn't an Apple team ID")]:
            code, _, err = self.run_bootstrap(**kwargs)
            self.assertEqual(code, 1)
            self.assertIn(message, err)
        self.assertFalse(self.output.exists())

    def test_the_default_folder_is_the_product_name(self):
        out = io.StringIO()
        work = Path(tempfile.mkdtemp())
        previous = Path.cwd()
        try:
            import os
            os.chdir(work)
            with contextlib.redirect_stdout(out):
                code = bootstrap.main(["--name", "Hello World", "--bundle-id", "com.example.hello", "--team-id", "ABCDE12345"], root=self.root)
        finally:
            os.chdir(previous)
        self.assertEqual(code, 0)
        self.assertTrue((work / "HelloWorld/.template-version").exists())


if __name__ == "__main__":
    unittest.main()
