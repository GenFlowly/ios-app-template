#!/usr/bin/env python3
"""Run one command with the workflow's secrets in its environment.

    SECRETS_JSON='${{ toJSON(secrets) }}' python3 scripts/run_with_secrets.py fastlane ios beta

A reusable workflow can't name an app's own secrets ahead of time (its `secrets` setting in APP_SETTINGS names
them), so it hands them all over as JSON, and only the step that runs this command gets them. `github_token` is left
out; the lanes never need it.
"""
from __future__ import annotations

import json
import os
import sys
from collections.abc import Callable, Mapping

LEFT_OUT = {"github_token"}


def environment(secrets_json: str, base: Mapping[str, str]) -> dict[str, str]:
    secrets = json.loads(secrets_json or "{}")
    if not isinstance(secrets, dict):
        raise ValueError("SECRETS_JSON isn't a JSON object")
    merged = {key: value for key, value in base.items() if key != "SECRETS_JSON"}
    merged.update({name: str(value) for name, value in secrets.items() if name.lower() not in LEFT_OUT})
    return merged


def main(argv: list[str] | None = None, environ: Mapping[str, str] = os.environ,
         execvpe: Callable[[str, list[str], dict[str, str]], object] = os.execvpe) -> int:
    command = sys.argv[1:] if argv is None else argv
    if not command:
        print("usage: run_with_secrets.py <command> [arguments…]", file=sys.stderr)
        return 2
    try:
        env = environment(environ.get("SECRETS_JSON", ""), environ)
    except ValueError as error:
        print(error, file=sys.stderr)
        return 2
    execvpe(command[0], command, env)
    return 0


if __name__ == "__main__":
    sys.exit(main())
