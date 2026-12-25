#!/usr/bin/env python3
"""Writes mind.xcodeproj from app.json and the files on disk.

The project is generated, never edited by hand: change app.json or add files,
then run this again. It grew out of the generator InterfaceKit's new-app.py
makes, which knows the app and its UI tests, and adds what mind. needs besides:

    App/              the app                              -> mind.app
    Activity/         the Live Activity, a widget extension -> mindActivity.appex
    Pilot/            the UI-test bundle that works the phone -> mindPilot-Runner.app
    Shared/Pilot/     compiled into the app and the Pilot
    Shared/Activity/  compiled into the app and the Live Activity
    Tests/            unit tests, hosted by the app        -> mindTests.xctest
    UITests/          the kit's checks and the app's own   -> mindUITests.xctest
    Resources/        the icon, privacy manifest and Settings page

Swift packages: InterfaceKit, at "kitVersion" (or the checkout at "kitPath"),
and any listed under "packages" in app.json.
"""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = json.loads((ROOT / "app.json").read_text())
PRODUCT = APP["product"]
ACTIVITY = PRODUCT + "Activity"
PILOT = PRODUCT + "Pilot"
TESTS = PRODUCT + "Tests"
UITESTS = PRODUCT + "UITests"
PROJECT = ROOT / f"{PRODUCT}.xcodeproj"
KIT_URL = "https://github.com/Kaizosha/InterfaceKit"
objects = {}

SOURCE_TYPES = {".swift": "sourcecode.swift", ".m": "sourcecode.c.objc"}
OTHER_TYPES = {".h": "sourcecode.c.h", ".plist": "text.plist.xml", ".entitlements": "text.plist.entitlements"}
RESOURCE_TYPES = {
    ".xcassets": "folder.assetcatalog",
    ".xcprivacy": "text.xml",
    ".icon": "folder.icon",
    ".bundle": "wrapper.plug-in",
    ".xcstrings": "text.json.xcstrings",
    ".wav": "audio.wav",
}


def ref(name):
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()


def add(name, kind, fields):
    identifier = ref(name)
    objects[identifier] = f"isa = {kind}; {fields}"
    return identifier


def quoted(value):
    return '"' + str(value).replace("\\", "\\\\").replace('"', '\\"') + '"'


def sequence(values):
    return "(" + ", ".join(values) + ("," if values else "") + ")"


def relative(path):
    return path.relative_to(ROOT).as_posix()


def file(path):
    kind = {**SOURCE_TYPES, **OTHER_TYPES, **RESOURCE_TYPES}[path.suffix]
    return add(relative(path), "PBXFileReference", f"lastKnownFileType = {kind}; name = {quoted(path.name)}; path = {quoted(relative(path))}; sourceTree = SOURCE_ROOT;")


def phase(target, name, kind, paths, extra=()):
    files = [add(f"build-{target}-{relative(path)}", "PBXBuildFile", f"fileRef = {file(path)};") for path in paths]
    return add(f"{target}-{name}", kind, f"buildActionMask = 2147483647; files = {sequence(files + list(extra))}; runOnlyForDeploymentPostprocessing = 0;")


def config_list(name, settings):
    configs = []
    for mode in ["Debug", "Release"]:
        values = dict(settings)
        values["SWIFT_OPTIMIZATION_LEVEL"] = quoted("-Onone" if mode == "Debug" else "-O")
        if mode == "Debug":
            values["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = quoted("DEBUG $(inherited)")
            values["ONLY_ACTIVE_ARCH"] = "YES"
            values["ENABLE_TESTABILITY"] = "YES"
        text = " ".join(f"{key} = {value};" for key, value in values.items())
        configs.append(add(f"{name}-{mode}", "XCBuildConfiguration", f"buildSettings = {{{text}}}; name = {mode};"))
    return add(f"{name}-configs", "XCConfigurationList", f"buildConfigurations = {sequence(configs)}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;")


def tree(folder, suffixes):
    base = ROOT / folder
    if not base.exists():
        return []
    return sorted(path for path in base.rglob("*") if path.suffix in suffixes and path.is_file())


def group(name, paths):
    return add(f"group-{name}", "PBXGroup", f"children = {sequence([file(path) for path in paths])}; name = {quoted(name)}; sourceTree = \"<group>\";")


def product(name, kind, filename):
    return add(f"{name}-product", "PBXFileReference", f"explicitFileType = {kind}; includeInIndex = 0; path = {quoted(filename)}; sourceTree = BUILT_PRODUCTS_DIR;")


def depends(name, on, on_name):
    proxy = add(f"{name}-proxy", "PBXContainerItemProxy", f"containerPortal = {ref('project')}; proxyType = 1; remoteGlobalIDString = {on}; remoteInfo = {quoted(on_name)};")
    return add(f"{name}-dependency", "PBXTargetDependency", f"target = {on}; targetProxy = {proxy};")


def target(name, title, kind, configs, phases, product_ref, dependencies=(), packages=()):
    fields = f"buildConfigurationList = {configs}; buildPhases = {sequence(phases)}; buildRules = (); dependencies = {sequence(list(dependencies))}; name = {quoted(title)};"
    if packages:
        fields += f" packageProductDependencies = {sequence(list(packages))};"
    return add(f"{name}-target", "PBXNativeTarget", fields + f" productName = {quoted(title)}; productReference = {product_ref}; productType = {quoted(kind)};")


PROJECT.mkdir(parents=True, exist_ok=True)
pilot_shared = tree("Shared/Pilot", SOURCE_TYPES)
activity_shared = tree("Shared/Activity", SOURCE_TYPES)
app_sources = tree("App", SOURCE_TYPES)
activity_sources = tree("Activity", SOURCE_TYPES)
pilot_sources = tree("Pilot", SOURCE_TYPES)
test_sources = tree("Tests", SOURCE_TYPES)
uitest_sources = tree("UITests", SOURCE_TYPES)
resources = sorted(path for path in (ROOT / "Resources").iterdir() if path.suffix in RESOURCE_TYPES) if (ROOT / "Resources").exists() else []
entitlements = ROOT / "App" / f"{PRODUCT}.entitlements"

common = {
    "IPHONEOS_DEPLOYMENT_TARGET": APP.get("deploymentTarget", "26.0"),
    "SDKROOT": "iphoneos",
    "SUPPORTED_PLATFORMS": quoted("iphoneos iphonesimulator"),
    "TARGETED_DEVICE_FAMILY": quoted("1,2"),
    "GENERATE_INFOPLIST_FILE": "YES",
    "CODE_SIGN_STYLE": "Automatic",
    "DEVELOPMENT_TEAM": APP["team"],
    "PRODUCT_NAME": quoted("$(TARGET_NAME)"),
    "CURRENT_PROJECT_VERSION": str(APP["build"]),
    "MARKETING_VERSION": quoted(APP["version"]),
}

# Swift packages. The kit comes from its released versions; "kitPath" in app.json uses a checkout instead, to try a kit change.
package_references = []
app_packages = []
if APP.get("kitPath"):
    kit = add("package-kit", "XCLocalSwiftPackageReference", f"relativePath = {quoted(APP['kitPath'])};")
else:
    kit = add("package-kit", "XCRemoteSwiftPackageReference",
              f"repositoryURL = {quoted(KIT_URL)}; requirement = {{kind = upToNextMajorVersion; minimumVersion = {APP['kitVersion']};}};")
package_references.append(kit)
app_packages.append(add("product-kit", "XCSwiftPackageProductDependency", f"package = {kit}; productName = InterfaceKit;"))
for entry in APP.get("packages", []):
    if entry.get("exact"):
        requirement = f"{{kind = exactVersion; version = {entry['exact']};}}"
    else:
        requirement = f"{{kind = upToNextMajorVersion; minimumVersion = {entry['from']};}}"
    reference = add(f"package-{entry['url']}", "XCRemoteSwiftPackageReference", f"repositoryURL = {quoted(entry['url'])}; requirement = {requirement};")
    package_references.append(reference)
    for name in entry["products"]:
        app_packages.append(add(f"product-{entry['url']}-{name}", "XCSwiftPackageProductDependency", f"package = {reference}; productName = {name};"))
app_package_files = [add(f"framework-{dependency}", "PBXBuildFile", f"productRef = {dependency};") for dependency in app_packages]

# The Live Activity: a widget extension, carried inside the app.
activity_target = None
activity_product = None
if activity_sources:
    activity_settings = dict(
        common,
        SWIFT_VERSION="6.0",
        PRODUCT_BUNDLE_IDENTIFIER=APP["bundleId"] + ".Activity",
        INFOPLIST_FILE=quoted("Activity/Info.plist"),
        INFOPLIST_KEY_CFBundleDisplayName=quoted(APP["name"]),
        LD_RUNPATH_SEARCH_PATHS=quoted("$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks"),
        APPLICATION_EXTENSION_API_ONLY="YES",
        SKIP_INSTALL="YES",
    )
    activity_product = product("activity", '"wrapper.app-extension"', ACTIVITY + ".appex")
    activity_target = target(
        "activity", ACTIVITY, "com.apple.product-type.app-extension", config_list("activity", activity_settings),
        [phase("activity", "sources", "PBXSourcesBuildPhase", activity_sources + activity_shared), phase("activity", "frameworks", "PBXFrameworksBuildPhase", [])],
        activity_product,
    )

# The app.
icons = [path.stem for path in resources if path.suffix == ".icon"]
app_settings = dict(
    common,
    SWIFT_VERSION="6.0",
    PRODUCT_NAME=quoted(PRODUCT),
    PRODUCT_BUNDLE_IDENTIFIER=APP["bundleId"],
    INFOPLIST_FILE=quoted("App/Info.plist"),
    INFOPLIST_KEY_CFBundleDisplayName=quoted(APP["name"]),
    INFOPLIST_KEY_NSMotionUsageDescription=quoted(APP["motionUsage"]),
    INFOPLIST_KEY_NSMicrophoneUsageDescription=quoted(APP["microphoneUsage"]),
    INFOPLIST_KEY_NSSpeechRecognitionUsageDescription=quoted(APP["speechUsage"]),
    INFOPLIST_KEY_NSLocalNetworkUsageDescription=quoted(APP["localNetworkUsage"]),
    INFOPLIST_KEY_UIApplicationSceneManifest_Generation="YES",
    INFOPLIST_KEY_UIApplicationSupportsMultipleScenes="NO",
    INFOPLIST_KEY_ITSAppUsesNonExemptEncryption="NO",
    INFOPLIST_KEY_LSApplicationCategoryType=quoted(APP["category"]),
    # The launch screen is the first moment of the opening, which keeps the status bar away. Home shows it.
    INFOPLIST_KEY_UIStatusBarHidden="YES",
    # Every orientation is listed; the kit decides which ones each screen takes.
    INFOPLIST_KEY_UISupportedInterfaceOrientations=quoted("UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"),
    INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad=quoted("UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"),
    LD_RUNPATH_SEARCH_PATHS=quoted("$(inherited) @executable_path/Frameworks"),
    ENABLE_PREVIEWS="YES",
    SKIP_INSTALL="NO",
)
if icons:
    app_settings["ASSETCATALOG_COMPILER_APPICON_NAME"] = quoted(icons[0])
if entitlements.exists():
    app_settings["CODE_SIGN_ENTITLEMENTS"] = quoted(relative(entitlements))
app_phases = [
    phase("app", "sources", "PBXSourcesBuildPhase", app_sources + pilot_shared + activity_shared),
    phase("app", "frameworks", "PBXFrameworksBuildPhase", [], app_package_files),
    phase("app", "resources", "PBXResourcesBuildPhase", resources),
]
app_dependencies = []
if activity_target:
    carried = add("embed-activity", "PBXBuildFile", f"fileRef = {activity_product}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }};")
    app_phases.append(add("app-embed", "PBXCopyFilesBuildPhase", f'buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = {sequence([carried])}; name = "Embed Foundation Extensions"; runOnlyForDeploymentPostprocessing = 0;'))
    app_dependencies.append(depends("app-activity", activity_target, ACTIVITY))
app_product = product("app", "wrapper.application", PRODUCT + ".app")
app_target = target("app", PRODUCT, "com.apple.product-type.application", config_list("app", app_settings), app_phases, app_product, app_dependencies, app_packages)

# Unit tests, hosted by the app.
test_settings = dict(
    common,
    SWIFT_VERSION="6.0",
    PRODUCT_BUNDLE_IDENTIFIER=APP["bundleId"] + ".Tests",
    BUNDLE_LOADER=quoted("$(TEST_HOST)"),
    TEST_HOST=quoted(f"$(BUILT_PRODUCTS_DIR)/{PRODUCT}.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/{PRODUCT}"),
)
test_product = product("tests", "wrapper.cfbundle", TESTS + ".xctest")
test_target = target(
    "tests", TESTS, "com.apple.product-type.bundle.unit-test", config_list("tests", test_settings),
    [phase("tests", "sources", "PBXSourcesBuildPhase", test_sources), phase("tests", "frameworks", "PBXFrameworksBuildPhase", [])],
    test_product, [depends("tests", app_target, PRODUCT)],
)

# The kit's checks of the opening, Start and Preferences, and the app's own, run from outside the app.
uitest_settings = dict(common, SWIFT_VERSION="6.0", PRODUCT_BUNDLE_IDENTIFIER=APP["bundleId"] + ".UITests", TEST_TARGET_NAME=quoted(PRODUCT))
uitest_product = product("uitests", "wrapper.cfbundle", UITESTS + ".xctest")
uitest_target = target(
    "uitests", UITESTS, "com.apple.product-type.bundle.ui-testing", config_list("uitests", uitest_settings),
    [phase("uitests", "sources", "PBXSourcesBuildPhase", uitest_sources), phase("uitests", "frameworks", "PBXFrameworksBuildPhase", [])],
    uitest_product, [depends("uitests", app_target, PRODUCT)],
)

# The Pilot: a UI-test bundle. Xcode wraps it in mindPilot-Runner.app, whose
# bundle identifier is this one with ".xctrunner" added.
pilot_settings = dict(
    common,
    SWIFT_VERSION="5.0",
    SWIFT_STRICT_CONCURRENCY="minimal",
    PRODUCT_BUNDLE_IDENTIFIER=APP["bundleId"] + ".Pilot",
    TEST_TARGET_NAME=quoted(PRODUCT),
    SWIFT_OBJC_BRIDGING_HEADER=quoted("Pilot/Private/Pilot-Bridging-Header.h"),
    CLANG_ENABLE_OBJC_ARC="YES",
    GCC_WARN_UNDECLARED_SELECTOR="NO",
)
pilot_product = product("pilot", "wrapper.cfbundle", PILOT + ".xctest")
pilot_target = target(
    "pilot", PILOT, "com.apple.product-type.bundle.ui-testing", config_list("pilot", pilot_settings),
    [phase("pilot", "sources", "PBXSourcesBuildPhase", pilot_sources + pilot_shared), phase("pilot", "frameworks", "PBXFrameworksBuildPhase", [])],
    pilot_product, [depends("pilot", app_target, PRODUCT)],
)

products = [app_product, test_product, uitest_product, pilot_product] + ([activity_product] if activity_product else [])
product_group = add("products", "PBXGroup", f"children = {sequence(products)}; name = Products; sourceTree = \"<group>\";")
groups = [
    group("App", app_sources + tree("App", {".plist", ".entitlements"})),
    group("Activity", activity_sources + tree("Activity", {".plist"})),
    group("Shared", pilot_shared + activity_shared),
    group("Pilot", pilot_sources + tree("Pilot", {".h"})),
    group("Tests", test_sources),
    group("UITests", uitest_sources),
    group("Resources", resources),
    product_group,
]
main_group = add("main-group", "PBXGroup", f"children = {sequence(groups)}; sourceTree = \"<group>\";")
project_configs = config_list("project", {"CLANG_ENABLE_MODULES": "YES", "SWIFT_STRICT_CONCURRENCY": "complete", "ENABLE_USER_SCRIPT_SANDBOXING": "YES"})
hosted = " ".join(f"{tested} = {{TestTargetID = {app_target};}};" for tested in [test_target, uitest_target, pilot_target])
targets = [app_target] + ([activity_target] if activity_target else []) + [test_target, uitest_target, pilot_target]
project = add("project", "PBXProject", f"attributes = {{BuildIndependentTargetsInParallel = YES; LastUpgradeCheck = 2700; TargetAttributes = {{{hosted}}};}}; buildConfigurationList = {project_configs}; compatibilityVersion = \"Xcode 16.0\"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en, Base); mainGroup = {main_group}; packageReferences = {sequence(package_references)}; productRefGroup = {product_group}; projectDirPath = \"\"; projectRoot = \"\"; targets = {sequence(targets)};")
body = "\n".join(f"\t\t{key} = {{{value}}};" for key, value in objects.items())
(PROJECT / "project.pbxproj").write_text(f"// !$*UTF8*$!\n{{\n\tarchiveVersion = 1;\n\tclasses = {{}};\n\tobjectVersion = 77;\n\tobjects = {{\n{body}\n\t}};\n\trootObject = {project};\n}}\n")

scheme_dir = PROJECT / "xcshareddata/xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)
container = f"container:{PRODUCT}.xcodeproj"


def reference(identifier, buildable, blueprint):
    return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{identifier}" BuildableName="{buildable}" BlueprintName="{blueprint}" ReferencedContainer="{container}"/>'


app_reference = reference(app_target, f"{PRODUCT}.app", PRODUCT)
test_reference = reference(test_target, f"{TESTS}.xctest", TESTS)
uitest_reference = reference(uitest_target, f"{UITESTS}.xctest", UITESTS)
pilot_reference = reference(pilot_target, f"{PILOT}.xctest", PILOT)


def scheme(name, testables, extra_entries=""):
    tests = "".join(f'<TestableReference skipped="NO">{testable}</TestableReference>' for testable in testables)
    (scheme_dir / f"{name}.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_reference}</BuildActionEntry>{extra_entries}</BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables>{tests}</Testables></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_reference}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_reference}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')


def for_testing(buildable):
    return f'<BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{buildable}</BuildActionEntry>'


# mind: the app, with the unit tests and the kit's checks. The Pilot is built with them and not run, so that a change
# that breaks it does not pass. mindPilot: the app and the Pilot, whose one test never ends.
scheme(PRODUCT, [test_reference, uitest_reference], for_testing(test_reference) + for_testing(uitest_reference) + for_testing(pilot_reference))
scheme(PILOT, [pilot_reference], for_testing(pilot_reference))
print(PROJECT)
