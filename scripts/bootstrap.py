#!/usr/bin/env python3
"""Make a new iOS app from the starter.

    scripts/bootstrap.py --name "Hello World" --bundle-id com.genflowly.hello --team-id FQ229A9NBM
    scripts/bootstrap.py ... --output ../hello                       # somewhere other than ./HelloWorld
    scripts/bootstrap.py ... --local-template . --local-components .components   # CI: this checkout, not a release

It copies Starter/ with every "Starter" name changed to the app's, and the starter's team ID and TEMPLATE_REF changed to
the app's team and the template's tag. It writes the Xcode project with the template package and the component library
pinned to exact versions (VERSION and COMPONENTS_VERSION), writes .template-version, and prints the steps a script
can't do. A folder it already set up is left alone.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import xcodeproj  # noqa: E402

TEMPLATE_URL = "https://github.com/GenFlowly/ios-app-template.git"
COMPONENTS_URL = "https://github.com/GenFlowly/ios-components.git"
# The starter's workflows call the template's at this placeholder, which becomes the pinned tag.
TEMPLATE_REF = "TEMPLATE_REF"
SKIPPED = {"project.json", "Starter.xcodeproj", "Starter.xctestplan", "xcuserdata", ".DS_Store", "build"}
TEXT_SUFFIXES = {".swift", ".xcstrings", ".xcconfig", ".plist", ".md", ".json", ".yml", ".yaml", ".rb", ".xcprivacy", ".entitlements", ".txt", ""}
BUNDLE_ID = re.compile(r"^[A-Za-z][A-Za-z0-9-]*(\.[A-Za-z0-9-]+)+$")
TEAM_ID = re.compile(r"^[A-Z0-9]{10}$")


class BootstrapError(Exception):
    """A reason to stop before writing anything."""


def product_name(display_name: str) -> str:
    words = re.findall(r"[A-Za-z0-9]+", display_name)
    product = "".join(word[0].upper() + word[1:] for word in words)
    if not product or not product[0].isalpha():
        raise BootstrapError(f"'{display_name}' needs a letter first, to make a product name from")
    return product


def rename(text: str, product: str, bundle_id: str) -> str:
    camel = product[0].lower() + product[1:]
    text = text.replace("com.genflowly.starter", bundle_id)
    text = text.replace("Starter", product)
    return text.replace("starter", camel)


def check_target(output: Path) -> None:
    if (output / ".template-version").exists():
        raise BootstrapError(f"{output} was already made from the template (.template-version exists). Nothing changed.")
    if output.exists() and any(output.iterdir()):
        raise BootstrapError(f"{output} isn't empty. Pick a new folder with --output. Nothing changed.")


def copy_starter(starter: Path, output: Path, product: str, bundle_id: str, substitutions: dict[str, str]) -> None:
    """Copies the starter renamed, and in its text files replaces each key of `substitutions` with its value."""
    for source in sorted(starter.rglob("*")):
        relative = source.relative_to(starter)
        if any(part in SKIPPED for part in relative.parts):
            continue
        target = output / Path(*(rename(part, product, bundle_id) for part in relative.parts))
        if source.is_dir():
            target.mkdir(parents=True, exist_ok=True)
        elif source.suffix in TEXT_SUFFIXES or source.name in ("Fastfile", "Appfile"):
            target.parent.mkdir(parents=True, exist_ok=True)
            text = rename(source.read_text(encoding="utf-8"), product, bundle_id)
            for key, value in substitutions.items():
                text = text.replace(key, value)
            target.write_text(text, encoding="utf-8")
        else:
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)


def project_spec(starter: Path, output: Path, display_name: str, product: str, bundle_id: str, team_id: str,
                 template: str, components: str) -> dict:
    spec = json.loads((starter / "project.json").read_text(encoding="utf-8"))
    spec.update(name=product, output_dir=str(output), bundle_id=bundle_id, team_id=team_id)
    spec["app_settings"] = {**spec.get("app_settings", {}), "INFOPLIST_KEY_CFBundleDisplayName": display_name}
    packages = []
    for package in spec["packages"]:
        products = {rename(target, product, bundle_id): names for target, names in package["products"].items()}
        is_template = package["name"] == "IOSAppTemplate"
        pin = template if is_template else components
        url = TEMPLATE_URL if is_template else COMPONENTS_URL
        if pin.startswith("path:"):
            source = {"path": os.path.relpath(pin.removeprefix("path:"), output)}
        else:
            source = {"url": url, "version": pin}
        packages.append({"name": package["name"], "products": products, **source})
    spec["packages"] = packages
    return spec


def next_steps(display_name: str, bundle_id: str, output: Path) -> str:
    return f"""Made {display_name} in {output}.

What a script can't do, in order (README.md lists where each value lives):
1. App Store Connect: create the app (Apps > + > New App, iOS, bundle ID {bundle_id}). Apple's API can't.
2. Add the app icon: {output}/{output.name}/Assets.xcassets/AppIcon.appiconset (1024 x 1024).
3. Replace the placeholder palette in Assets.xcassets/Palette and fill in the app section of AGENTS.md.
4. Sentry: create a project for the app, then set the repo secrets IOS_SENTRY_DSN, SENTRY_ORG, SENTRY_PROJECT and
   SENTRY_AUTH_TOKEN. Signing and App Store Connect keys come from the GenFlowly organisation secrets.
5. Set the repo secret UPGRADE_TOKEN (a GitHub App or fine-grained token with contents, pull requests and workflows
   write access) for the weekly upgrade PRs.
6. Create the GitHub repo, push to development, and the first build goes to TestFlight.
"""


def main(argv: list[str] | None = None, root: Path | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--name", required=True, help="the app's display name, such as \"Hello World\"")
    parser.add_argument("--bundle-id", required=True)
    parser.add_argument("--team-id", required=True)
    parser.add_argument("--output", type=Path, help="defaults to ./<ProductName>")
    parser.add_argument("--local-template", type=Path, help="use this template checkout instead of the pinned release")
    parser.add_argument("--local-components", type=Path, help="use this component library checkout instead of the pinned release")
    args = parser.parse_args(argv)

    root = root or Path(__file__).resolve().parent.parent
    starter = root / "Starter"
    try:
        product = product_name(args.name)
        if not BUNDLE_ID.match(args.bundle_id):
            raise BootstrapError(f"'{args.bundle_id}' isn't a bundle ID, such as com.genflowly.hello")
        if not TEAM_ID.match(args.team_id):
            raise BootstrapError(f"'{args.team_id}' isn't an Apple team ID (10 capital letters and digits)")
        output = (args.output or Path.cwd() / product).resolve()
        check_target(output)
    except BootstrapError as error:
        print(error, file=sys.stderr)
        return 1

    template_version = (root / "VERSION").read_text(encoding="utf-8").strip()
    components_version = (root / "COMPONENTS_VERSION").read_text(encoding="utf-8").strip()
    template = f"path:{args.local_template.resolve()}" if args.local_template else template_version
    components = f"path:{args.local_components.resolve()}" if args.local_components else components_version

    starter_team = json.loads((starter / "project.json").read_text(encoding="utf-8"))["team_id"]
    substitutions = {starter_team: args.team_id, TEMPLATE_REF: f"v{template_version}"}
    output.mkdir(parents=True, exist_ok=True)
    copy_starter(starter, output, product, args.bundle_id, substitutions)
    xcodeproj.generate(project_spec(starter, output, args.name, product, args.bundle_id, args.team_id, template, components))
    (output / ".template-version").write_text(template_version + "\n", encoding="utf-8")
    print(next_steps(args.name, args.bundle_id, output))
    return 0


if __name__ == "__main__":
    sys.exit(main())
