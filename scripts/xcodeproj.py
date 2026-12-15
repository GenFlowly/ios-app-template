#!/usr/bin/env python3
"""Writes an Xcode project for an app: an app, a unit test and a UI test target on synchronized folders, Swift package
products (local paths or exact remote versions), optional xcconfig base configurations, a shared scheme, and a test
plan with coverage on. Object IDs come from names, so the same spec always writes the same project.

    scripts/xcodeproj.py spec.json

bootstrap.py writes every new app's project with it, and Starter/Starter.xcodeproj is written from Starter/project.json
the same way (CI checks the committed project still matches).
"""
import hashlib
import json
import sys
import uuid
from pathlib import Path


def object_id(*parts):
    return hashlib.md5("/".join(parts).encode()).hexdigest()[:24].upper()


PLAIN = set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._/")


def q(value):
    """A pbxproj string: bare when it's a simple word, quoted otherwise."""
    value = str(value)
    if value and set(value) <= PLAIN and not value[0].isdigit():
        return value
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


def settings_block(settings, indent="\t\t\t\t"):
    lines = []
    for key in sorted(settings):
        value = settings[key]
        if isinstance(value, list):
            lines.append(f"{indent}{key} = ({', '.join(q(v) for v in value)});")
        else:
            lines.append(f"{indent}{key} = {q(value)};")
    return "\n".join(lines)


def generate(spec):
    name = spec["name"]
    root = Path(spec["output_dir"])
    app, tests, uitests = name, f"{name}Tests", f"{name}UITests"
    folders = {app: spec.get("app_folder", app), tests: f"{name}Tests", uitests: f"{name}UITests"}
    P = lambda *p: object_id(name, *p)

    project_id = P("project")
    main_group, products_group = P("group/main"), P("group/products")
    targets = [app, tests, uitests]
    target_id = {t: P("target", t) for t in targets}
    product_ref = {t: P("product", t) for t in targets}
    sync_group = {t: P("sync", t) for t in targets}
    phases = {t: {k: P("phase", t, k) for k in ("sources", "frameworks", "resources")} for t in targets}
    config_list = {t: P("configlist", t) for t in targets}
    project_config_list = P("configlist/project")
    configs = {(t, c): P("config", t, c) for t in targets + ["project"] for c in ("Debug", "Release")}

    packages = spec.get("packages", [])
    package_id = {p["name"]: P("package", p["name"]) for p in packages}
    product_dep, build_file = {}, {}
    for package in packages:
        for target, products in package["products"].items():
            for product in products:
                product_dep[(target, product)] = P("productdep", target, product)
                build_file[(target, product)] = P("buildfile", target, product)

    xcconfigs = spec.get("xcconfigs", {})
    xcconfig_ref = {cfg: P("xcconfig", path) for cfg, path in xcconfigs.items()}
    xcconfig_group = P("group/xcconfig")

    out = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {", "\t};", "\tobjectVersion = 77;", "\tobjects = {", ""]

    if build_file:
        out.append("/* Begin PBXBuildFile section */")
        for (target, product), bid in build_file.items():
            out.append(f"\t\t{bid} /* {product} in Frameworks */ = {{isa = PBXBuildFile; productRef = {product_dep[(target, product)]} /* {product} */; }};")
        out.append("/* End PBXBuildFile section */\n")

    out.append("/* Begin PBXContainerItemProxy section */")
    for t in (tests, uitests):
        out += [f"\t\t{P('proxy', t)} = {{", "\t\t\tisa = PBXContainerItemProxy;", f"\t\t\tcontainerPortal = {project_id};",
                "\t\t\tproxyType = 1;", f"\t\t\tremoteGlobalIDString = {target_id[app]};", f"\t\t\tremoteInfo = {q(app)};", "\t\t};"]
    out.append("/* End PBXContainerItemProxy section */\n")

    out.append("/* Begin PBXFileReference section */")
    kinds = {app: ("wrapper.application", ".app"), tests: ("wrapper.cfbundle", ".xctest"), uitests: ("wrapper.cfbundle", ".xctest")}
    for t in targets:
        kind, ext = kinds[t]
        out.append(f"\t\t{product_ref[t]} /* {t}{ext} */ = {{isa = PBXFileReference; explicitFileType = {kind}; includeInIndex = 0; path = {q(t + ext)}; sourceTree = BUILT_PRODUCTS_DIR; }};")
    for cfg, path in xcconfigs.items():
        out.append(f"\t\t{xcconfig_ref[cfg]} /* {Path(path).name} */ = {{isa = PBXFileReference; lastKnownFileType = text.xcconfig; path = {q(Path(path).name)}; sourceTree = \"<group>\"; }};")
    out.append("/* End PBXFileReference section */\n")

    out.append("/* Begin PBXFileSystemSynchronizedRootGroup section */")
    for t in targets:
        out += [f"\t\t{sync_group[t]} /* {folders[t]} */ = {{", "\t\t\tisa = PBXFileSystemSynchronizedRootGroup;",
                f"\t\t\tpath = {q(folders[t])};", '\t\t\tsourceTree = "<group>";', "\t\t};"]
    out.append("/* End PBXFileSystemSynchronizedRootGroup section */\n")

    out.append("/* Begin PBXFrameworksBuildPhase section */")
    for t in targets:
        files = [f"\t\t\t\t{build_file[k]} /* {k[1]} in Frameworks */," for k in build_file if k[0] == t]
        out += [f"\t\t{phases[t]['frameworks']} = {{", "\t\t\tisa = PBXFrameworksBuildPhase;", "\t\t\tbuildActionMask = 2147483647;",
                "\t\t\tfiles = (", *files, "\t\t\t);", "\t\t\trunOnlyForDeploymentPostprocessing = 0;", "\t\t};"]
    out.append("/* End PBXFrameworksBuildPhase section */\n")

    out.append("/* Begin PBXGroup section */")
    children = [sync_group[t] for t in targets]
    if xcconfigs:
        children.append(xcconfig_group)
    children.append(products_group)
    out += [f"\t\t{main_group} = {{", "\t\t\tisa = PBXGroup;", "\t\t\tchildren = (", *[f"\t\t\t\t{c}," for c in children], "\t\t\t);", '\t\t\tsourceTree = "<group>";', "\t\t};"]
    if xcconfigs:
        group_path = str(Path(next(iter(xcconfigs.values()))).parent)
        out += [f"\t\t{xcconfig_group} /* {group_path} */ = {{", "\t\t\tisa = PBXGroup;", "\t\t\tchildren = (",
                *[f"\t\t\t\t{xcconfig_ref[c]}," for c in xcconfigs], "\t\t\t);", f"\t\t\tpath = {q(group_path)};", '\t\t\tsourceTree = "<group>";', "\t\t};"]
    out += [f"\t\t{products_group} /* Products */ = {{", "\t\t\tisa = PBXGroup;", "\t\t\tchildren = (", *[f"\t\t\t\t{product_ref[t]}," for t in targets],
            "\t\t\t);", "\t\t\tname = Products;", '\t\t\tsourceTree = "<group>";', "\t\t};"]
    out.append("/* End PBXGroup section */\n")

    out.append("/* Begin PBXNativeTarget section */")
    types = {app: "com.apple.product-type.application", tests: "com.apple.product-type.bundle.unit-test", uitests: "com.apple.product-type.bundle.ui-testing"}
    for t in targets:
        deps = [] if t == app else [P("dep", t)]
        pdeps = [f"\t\t\t\t{product_dep[k]} /* {k[1]} */," for k in product_dep if k[0] == t]
        out += [f"\t\t{target_id[t]} /* {t} */ = {{", "\t\t\tisa = PBXNativeTarget;", f"\t\t\tbuildConfigurationList = {config_list[t]};",
                "\t\t\tbuildPhases = (", f"\t\t\t\t{phases[t]['sources']},", f"\t\t\t\t{phases[t]['frameworks']},", f"\t\t\t\t{phases[t]['resources']},", "\t\t\t);",
                "\t\t\tbuildRules = (", "\t\t\t);", "\t\t\tdependencies = (", *[f"\t\t\t\t{d}," for d in deps], "\t\t\t);",
                "\t\t\tfileSystemSynchronizedGroups = (", f"\t\t\t\t{sync_group[t]},", "\t\t\t);", f"\t\t\tname = {q(t)};",
                "\t\t\tpackageProductDependencies = (", *pdeps, "\t\t\t);", f"\t\t\tproductName = {q(t)};",
                f"\t\t\tproductReference = {product_ref[t]};", f"\t\t\tproductType = {q(types[t])};", "\t\t};"]
    out.append("/* End PBXNativeTarget section */\n")

    out.append("/* Begin PBXProject section */")
    regions = spec.get("regions", ["en", "Base"])
    out += [f"\t\t{project_id} /* Project object */ = {{", "\t\t\tisa = PBXProject;", "\t\t\tattributes = {", "\t\t\t\tBuildIndependentTargetsInParallel = 1;",
            "\t\t\t\tLastSwiftUpdateCheck = 2720;", "\t\t\t\tLastUpgradeCheck = 2720;", "\t\t\t\tTargetAttributes = {"]
    for t in targets:
        out += [f"\t\t\t\t\t{target_id[t]} = {{", "\t\t\t\t\t\tCreatedOnToolsVersion = 27.2;"]
        if t != app:
            out.append(f"\t\t\t\t\t\tTestTargetID = {target_id[app]};")
        out.append("\t\t\t\t\t};")
    out += ["\t\t\t\t};", "\t\t\t};", f"\t\t\tbuildConfigurationList = {project_config_list};", "\t\t\tdevelopmentRegion = en;", "\t\t\thasScannedForEncodings = 0;",
            "\t\t\tknownRegions = (", *[f"\t\t\t\t{q(r)}," for r in regions], "\t\t\t);", f"\t\t\tmainGroup = {main_group};", "\t\t\tminimizedProjectReferenceProxies = 1;"]
    if packages:
        out += ["\t\t\tpackageReferences = (", *[f"\t\t\t\t{package_id[p['name']]}," for p in packages], "\t\t\t);"]
    out += ["\t\t\tpreferredProjectObjectVersion = 77;", f"\t\t\tproductRefGroup = {products_group};", '\t\t\tprojectDirPath = "";', '\t\t\tprojectRoot = "";',
            "\t\t\ttargets = (", *[f"\t\t\t\t{target_id[t]}," for t in targets], "\t\t\t);", "\t\t};"]
    out.append("/* End PBXProject section */\n")

    for section, key in (("PBXResourcesBuildPhase", "resources"), ("PBXSourcesBuildPhase", "sources")):
        out.append(f"/* Begin {section} section */")
        for t in targets:
            out += [f"\t\t{phases[t][key]} = {{", f"\t\t\tisa = {section};", "\t\t\tbuildActionMask = 2147483647;", "\t\t\tfiles = (", "\t\t\t);",
                    "\t\t\trunOnlyForDeploymentPostprocessing = 0;", "\t\t};"]
        out.append(f"/* End {section} section */\n")

    out.append("/* Begin PBXTargetDependency section */")
    for t in (tests, uitests):
        out += [f"\t\t{P('dep', t)} = {{", "\t\t\tisa = PBXTargetDependency;", f"\t\t\ttarget = {target_id[app]};", f"\t\t\ttargetProxy = {P('proxy', t)};", "\t\t};"]
    out.append("/* End PBXTargetDependency section */\n")

    common = {
        "ALWAYS_SEARCH_USER_PATHS": "NO", "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES", "CLANG_ANALYZER_NONNULL": "YES",
        "CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES", "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
        "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE", "COPY_PHASE_STRIP": "NO", "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "ENABLE_USER_SCRIPT_SANDBOXING": "YES", "GCC_C_LANGUAGE_STANDARD": "gnu17", "IPHONEOS_DEPLOYMENT_TARGET": spec.get("deployment_target", "18.0"),
        "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES", "MTL_FAST_MATH": "YES", "SDKROOT": "iphoneos", "SWIFT_VERSION": "6.0",
        "TARGETED_DEVICE_FAMILY": spec.get("device_family", "1"), "STRING_CATALOG_GENERATE_SYMBOLS": "NO",
    }
    per_config = {
        "Debug": {"DEBUG_INFORMATION_FORMAT": "dwarf", "ENABLE_TESTABILITY": "YES", "GCC_DYNAMIC_NO_PIC": "NO", "GCC_OPTIMIZATION_LEVEL": "0",
                  "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"], "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE", "ONLY_ACTIVE_ARCH": "YES",
                  "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)", "SWIFT_OPTIMIZATION_LEVEL": "-Onone"},
        "Release": {"DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym", "ENABLE_NS_ASSERTIONS": "NO", "MTL_ENABLE_DEBUG_INFO": "NO",
                    "SWIFT_COMPILATION_MODE": "wholemodule", "VALIDATE_PRODUCT": "YES"},
    }
    bundle = spec["bundle_id"]
    target_settings = {
        app: {"ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon", "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor", "CODE_SIGN_STYLE": "Automatic",
              "CURRENT_PROJECT_VERSION": "1", "ENABLE_PREVIEWS": "YES", "GENERATE_INFOPLIST_FILE": "YES", "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
              "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES", "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
              "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait", "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
              "MARKETING_VERSION": spec.get("marketing_version", "1.0"), "PRODUCT_BUNDLE_IDENTIFIER": bundle, "PRODUCT_NAME": "$(TARGET_NAME)", "SWIFT_EMIT_LOC_STRINGS": "YES",
              **spec.get("app_settings", {})},
        tests: {"BUNDLE_LOADER": "$(TEST_HOST)", "CODE_SIGN_STYLE": "Automatic", "CURRENT_PROJECT_VERSION": "1", "GENERATE_INFOPLIST_FILE": "YES",
                "MARKETING_VERSION": spec.get("marketing_version", "1.0"), "PRODUCT_BUNDLE_IDENTIFIER": f"{bundle}.tests", "PRODUCT_NAME": "$(TARGET_NAME)",
                "SWIFT_EMIT_LOC_STRINGS": "NO", "TEST_HOST": f"$(BUILT_PRODUCTS_DIR)/{app}.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/{app}"},
        uitests: {"CODE_SIGN_STYLE": "Automatic", "CURRENT_PROJECT_VERSION": "1", "GENERATE_INFOPLIST_FILE": "YES", "MARKETING_VERSION": spec.get("marketing_version", "1.0"),
                  "PRODUCT_BUNDLE_IDENTIFIER": f"{bundle}.uitests", "PRODUCT_NAME": "$(TARGET_NAME)", "SWIFT_EMIT_LOC_STRINGS": "NO", "TEST_TARGET_NAME": app},
    }
    if spec.get("team_id"):
        for t in targets:
            target_settings[t]["DEVELOPMENT_TEAM"] = spec["team_id"]

    out.append("/* Begin XCBuildConfiguration section */")
    for owner in ["project"] + targets:
        for cfg in ("Debug", "Release"):
            settings = {**common, **per_config[cfg]} if owner == "project" else dict(target_settings[owner])
            lines = [f"\t\t{configs[(owner, cfg)]} /* {cfg} */ = {{", "\t\t\tisa = XCBuildConfiguration;"]
            if owner == app and cfg in xcconfigs:
                lines.append(f"\t\t\tbaseConfigurationReference = {xcconfig_ref[cfg]} /* {Path(xcconfigs[cfg]).name} */;")
            lines += ["\t\t\tbuildSettings = {", settings_block(settings), "\t\t\t};", f"\t\t\tname = {cfg};", "\t\t};"]
            out += lines
    out.append("/* End XCBuildConfiguration section */\n")

    out.append("/* Begin XCConfigurationList section */")
    for owner, list_id in [("project", project_config_list)] + [(t, config_list[t]) for t in targets]:
        out += [f"\t\t{list_id} = {{", "\t\t\tisa = XCConfigurationList;", "\t\t\tbuildConfigurations = (",
                f"\t\t\t\t{configs[(owner, 'Debug')]} /* Debug */,", f"\t\t\t\t{configs[(owner, 'Release')]} /* Release */,", "\t\t\t);",
                "\t\t\tdefaultConfigurationIsVisible = 0;", "\t\t\tdefaultConfigurationName = Release;", "\t\t};"]
    out.append("/* End XCConfigurationList section */\n")

    local = [p for p in packages if p.get("path")]
    remote = [p for p in packages if p.get("url")]
    if local:
        out.append("/* Begin XCLocalSwiftPackageReference section */")
        for p in local:
            out += [f"\t\t{package_id[p['name']]} /* XCLocalSwiftPackageReference \"{p['path']}\" */ = {{", "\t\t\tisa = XCLocalSwiftPackageReference;",
                    f"\t\t\trelativePath = {q(p['path'])};", "\t\t};"]
        out.append("/* End XCLocalSwiftPackageReference section */\n")
    if remote:
        out.append("/* Begin XCRemoteSwiftPackageReference section */")
        for p in remote:
            out += [f"\t\t{package_id[p['name']]} /* XCRemoteSwiftPackageReference \"{p['name']}\" */ = {{", "\t\t\tisa = XCRemoteSwiftPackageReference;",
                    f"\t\t\trepositoryURL = {q(p['url'])};", "\t\t\trequirement = {", "\t\t\t\tkind = exactVersion;", f"\t\t\t\tversion = {q(p['version'])};",
                    "\t\t\t};", "\t\t};"]
        out.append("/* End XCRemoteSwiftPackageReference section */\n")
    if product_dep:
        out.append("/* Begin XCSwiftPackageProductDependency section */")
        for package in packages:
            for target, products in package["products"].items():
                for product in products:
                    out += [f"\t\t{product_dep[(target, product)]} /* {product} */ = {{", "\t\t\tisa = XCSwiftPackageProductDependency;",
                            f"\t\t\tpackage = {package_id[package['name']]};", f"\t\t\tproductName = {q(product)};", "\t\t};"]
        out.append("/* End XCSwiftPackageProductDependency section */\n")

    out += ["\t};", f"\trootObject = {project_id} /* Project object */;", "}", ""]

    project_dir = root / f"{name}.xcodeproj"
    project_dir.mkdir(parents=True, exist_ok=True)
    (project_dir / "project.pbxproj").write_text("\n".join(out))
    (project_dir / "project.xcworkspace").mkdir(exist_ok=True)
    (project_dir / "project.xcworkspace/contents.xcworkspacedata").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n<Workspace\n   version = "1.0">\n   <FileRef\n      location = "self:">\n   </FileRef>\n</Workspace>\n')

    ref = lambda t, ext: (f'            <BuildableReference\n               BuildableIdentifier = "primary"\n               BlueprintIdentifier = "{target_id[t]}"\n'
                          f'               BuildableName = "{t}{ext}"\n               BlueprintName = "{t}"\n               ReferencedContainer = "container:{name}.xcodeproj">\n            </BuildableReference>')
    plan = spec.get("test_plan", f"{name}.xctestplan")
    scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2720"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES"
      buildArchitectures = "Automatic">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
{ref(app, ".app")}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <TestPlans>
         <TestPlanReference
            reference = "container:{plan}"
            default = "YES">
         </TestPlanReference>
      </TestPlans>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
{ref(app, ".app")}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
{ref(app, ".app")}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
'''
    scheme_dir = project_dir / "xcshareddata/xcschemes"
    scheme_dir.mkdir(parents=True, exist_ok=True)
    (scheme_dir / f"{name}.xcscheme").write_text(scheme)

    container = f"container:{name}.xcodeproj"
    test_targets = [{"target": {"containerPath": container, "identifier": target_id[t], "name": t}} for t in (tests, uitests)]
    for package_target in spec.get("package_test_targets", []):
        test_targets.insert(0, {"target": {"containerPath": f"container:{package_target['path']}", "identifier": package_target["name"], "name": package_target["name"]}})
    test_plan = {
        "configurations": [{"id": str(uuid.UUID(hashlib.md5((name + 'plan').encode()).hexdigest())).upper(), "name": "Default", "options": {}}],
        "defaultOptions": {
            "codeCoverage": True,
            "targetForVariableExpansion": {"containerPath": container, "identifier": target_id[app], "name": app},
            **spec.get("test_plan_options", {}),
        },
        "testTargets": test_targets,
        "version": 1,
    }
    (root / plan).write_text(json.dumps(test_plan, indent=2) + "\n")
    return {"targets": target_id}


def load(spec_path):
    """A spec file, with output_dir resolved against the file's own folder."""
    spec = json.loads(Path(spec_path).read_text())
    spec["output_dir"] = str((Path(spec_path).parent / spec.get("output_dir", ".")).resolve())
    return spec


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if len(argv) != 1:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    print(json.dumps(generate(load(argv[0])), indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
