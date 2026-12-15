import contextlib
import io
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import run_with_secrets as rws  # noqa: E402


class EnvironmentTests(unittest.TestCase):
    def test_secrets_join_the_environment_without_the_github_token_or_the_json(self):
        env = rws.environment('{"IOS_API_KEY": "abc", "github_token": "ghs", "NUMBER": 7}', {"PATH": "/bin", "SECRETS_JSON": "{}"})
        self.assertEqual(env, {"PATH": "/bin", "IOS_API_KEY": "abc", "NUMBER": "7"})

    def test_no_secrets_is_an_empty_object(self):
        self.assertEqual(rws.environment("", {"PATH": "/bin"}), {"PATH": "/bin"})

    def test_a_list_is_refused(self):
        with self.assertRaises(ValueError):
            rws.environment("[1]", {})


class MainTests(unittest.TestCase):
    def test_runs_the_command_with_the_secrets(self):
        calls = []
        code = rws.main(["fastlane", "ios", "beta"], {"SECRETS_JSON": '{"A": "1"}', "HOME": "/h"}, lambda *a: calls.append(a))
        self.assertEqual(code, 0)
        self.assertEqual(calls, [("fastlane", ["fastlane", "ios", "beta"], {"HOME": "/h", "A": "1"})])

    def test_no_command_or_bad_json_stops(self):
        err = io.StringIO()
        with contextlib.redirect_stderr(err):
            self.assertEqual(rws.main([], {}, lambda *a: None), 2)
            self.assertEqual(rws.main(["true"], {"SECRETS_JSON": "{"}, lambda *a: None), 2)
        self.assertIn("usage", err.getvalue())


if __name__ == "__main__":
    unittest.main()
