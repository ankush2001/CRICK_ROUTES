"""Regenerates ios/CrickRoutes.xcodeproj (project.pbxproj + the shared CrickRoutes scheme).

Deterministic IDs, so re-running produces no diff unless settings change. Sources live in
synchronized folders (CrickRoutes/, CrickRoutesTests/, CrickRoutesUITests/), so adding Swift
files never needs this. Run it only when targets, build settings, packages or phases change:

    python3 ios/tools/gen_pbxproj.py

Targets
- CrickRoutes          the app
- CrickRoutesTests     unit tests hosted in the app (Swift Testing, `@testable import CrickRoutes`)
- CrickRoutesUITests   UI tests driving the real app (XCTest / XCUIApplication)

Packages
- Local:  Packages/CRCore, Packages/CRDesign
- Remote: `remote_packages` below, each pinned to an exact version (XCRemoteSwiftPackageReference).
  To bump one, change its version, re-run this script, then resolve once
  (`xcodebuild -resolvePackageDependencies`) so Package.resolved matches, and commit both.

Package products are linked into the app only. Test code can still `import CRScoring` etc.:
the modules are in the build products and the symbols resolve against the host app
(BUNDLE_LOADER), which avoids a second static copy of every package inside the test bundle.
"""
import hashlib, os

def I(name):
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()

# App target IDs keep their original names so regenerating never churns the existing project.
g = {k: I("cr-" + k) for k in (
    "app_product app_group main_group products frameworks_phase sources_phase resources_phase script_phase "
    "target target_cfgs proj proj_cfgs proj_debug proj_release tgt_debug tgt_release pkg_core pkg_design "
    "dep_contract dep_domain dep_engines dep_design dep_scoring bf_contract bf_domain bf_engines bf_design bf_scoring "
    "dep_pose bf_pose dep_ballvision bf_ballvision script_gsi "
    # Test targets
    "ut_product ut_group ut_target ut_cfgs ut_debug ut_release ut_sources ut_frameworks ut_resources ut_dep ut_proxy "
    "ui_product ui_group ui_target ui_cfgs ui_debug ui_release ui_sources ui_frameworks ui_resources ui_dep ui_proxy"
).split()}

# Remote Swift packages, pinned to exact versions: (key, repository URL, version, products).
# Firebase is optional at runtime: without GoogleService-Info.plist the app never calls it
# (see Data/AuthCloudSetup.swift and docs/FIREBASE.md).
remote_packages = [
    ("firebase", "https://github.com/firebase/firebase-ios-sdk", "12.19.2",
     ["FirebaseCore", "FirebaseAuth", "FirebaseFirestore"]),
    ("googlesignin", "https://github.com/google/GoogleSignIn-iOS", "10.0.0", ["GoogleSignIn"]),
]
for key, url, _, products in remote_packages:
    g["pkg_" + key] = I("cr-pkg_" + key)
    for prod in products:
        g["dep_" + prod] = I("cr-dep_" + prod)
        g["bf_" + prod] = I("cr-bf_" + prod)

def repo_name(url):
    return url.rstrip("/").split("/")[-1]

script = r'''set -euo pipefail
# Bundle the shared contract (fixtures + configs) so the mock engine and domain rules can load them.
# -X strips extended attributes (iCloud-synced sources otherwise break codesigning).
DEST="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/Contract"
mkdir -p "$DEST/fixtures" "$DEST/config"
cp -X "${SRCROOT}/../contract/fixtures/"*.json "$DEST/fixtures/"
cp -X "${SRCROOT}/../contract/config/"*.json "$DEST/config/"
'''
# Google sign-in (and phone sign-in's reCAPTCHA fallback) return to the app through URL types
# built from GoogleService-Info.plist. When that file is missing (CI, fresh clones) this does
# nothing, and the app runs local-only. It edits the processed Info.plist, so it runs after it.
gsi_script = r'''set -euo pipefail
GSI="${SRCROOT}/CrickRoutes/GoogleService-Info.plist"
PLIST="${TARGET_BUILD_DIR}/${INFOPLIST_PATH}"
if [ ! -f "$GSI" ]; then
  echo "note: No GoogleService-Info.plist, so cloud sign-in is off in this build (docs/FIREBASE.md)."
  exit 0
fi
/usr/bin/python3 - "$GSI" "$PLIST" <<'PY'
import plistlib, sys
gsi_path, info_path = sys.argv[1], sys.argv[2]
with open(gsi_path, "rb") as f:
    gsi = plistlib.load(f)
with open(info_path, "rb") as f:
    raw = f.read()
info = plistlib.loads(raw)
fmt = plistlib.FMT_BINARY if raw.startswith(b"bplist") else plistlib.FMT_XML
schemes = []
if gsi.get("REVERSED_CLIENT_ID"):
    schemes.append(("app.crickroutes.ios.google", gsi["REVERSED_CLIENT_ID"]))
else:
    print("warning: GoogleService-Info.plist has no REVERSED_CLIENT_ID. Enable Google sign-in in the Firebase console, then download the file again.")
if gsi.get("GOOGLE_APP_ID"):
    schemes.append(("app.crickroutes.ios.firebase-auth", "app-" + gsi["GOOGLE_APP_ID"].replace(":", "-")))
ours = {name for name, _ in schemes}
types = [t for t in info.get("CFBundleURLTypes", []) if t.get("CFBundleURLName") not in ours]
types += [{"CFBundleURLName": n, "CFBundleURLSchemes": [u], "CFBundleTypeRole": "Editor"} for n, u in schemes]
info["CFBundleURLTypes"] = types
with open(info_path, "wb") as f:
    plistlib.dump(info, f, fmt=fmt)
print("note: Cloud sign-in URL types added:", ", ".join(u for _, u in schemes))
PY
'''

def shell_escape(text):
    return text.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')

esc = shell_escape(script)
gsi_esc = shell_escape(gsi_script)

common_proj = '''				ALWAYS_SEARCH_USER_PATHS = NO;
				ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 18.0;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MTL_FAST_MATH = YES;
				SDKROOT = iphoneos;
				SWIFT_VERSION = 6.0;
'''
proj_debug = common_proj + '''				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_TESTABILITY = YES;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = ("DEBUG=1", "$(inherited)", );
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
'''
proj_release = common_proj + '''				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				MTL_ENABLE_DEBUG_INFO = NO;
				SWIFT_COMPILATION_MODE = wholemodule;
				VALIDATE_PRODUCT = YES;
'''
tgt = '''				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = NO;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_FILE = Config/CrickRoutes-Info.plist;
				INFOPLIST_KEY_CFBundleDisplayName = "Crick Routes";
				INFOPLIST_KEY_NSCameraUsageDescription = "Record your batting so Crick Routes can analyse each delivery, and scan Crick Routes QR codes to add teams and matches. Video stays private to you.";
				INFOPLIST_KEY_NSPhotoLibraryAddUsageDescription = "Crick Routes saves your batting videos to Photos only when you ask it to. It can add videos but can't see your other photos.";
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;
				LD_RUNPATH_SEARCH_PATHS = ("$(inherited)", "@executable_path/Frameworks", );
				MARKETING_VERSION = 0.1;
				OTHER_LDFLAGS = ("$(inherited)", "-ObjC", );
				PRODUCT_BUNDLE_IDENTIFIER = app.crickroutes.ios;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_APPROACHABLE_CONCURRENCY = YES;
				SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor;
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = 1;
'''
# Unit tests run inside the app process, so they can reach app code with @testable import.
ut = '''				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 0.1;
				PRODUCT_BUNDLE_IDENTIFIER = app.crickroutes.ios.tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_APPROACHABLE_CONCURRENCY = YES;
				SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor;
				SWIFT_EMIT_LOC_STRINGS = NO;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/CrickRoutes.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/CrickRoutes";
'''
# UI tests run in a separate runner process that drives the app.
ui = '''				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				GENERATE_INFOPLIST_FILE = YES;
				MARKETING_VERSION = 0.1;
				PRODUCT_BUNDLE_IDENTIFIER = app.crickroutes.ios.uitests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_APPROACHABLE_CONCURRENCY = YES;
				SWIFT_EMIT_LOC_STRINGS = NO;
				TARGETED_DEVICE_FAMILY = 1;
				TEST_TARGET_NAME = CrickRoutes;
'''
deps = [("contract", "CRContract"), ("domain", "CRDomain"), ("engines", "CREngines"), ("scoring", "CRScoring"), ("design", "CRDesign"),
        ("pose", "CRPoseVision"), ("ballvision", "CRBallVision")]
deps += [(prod, prod) for _, _, _, products in remote_packages for prod in products]

def lines(fmt):
    return "".join(fmt.format(id_bf=g["bf_" + k], id_dep=g["dep_" + k], n=n) for k, n in deps)

# The package each remote product comes from (local products need no `package` line).
product_package = {prod: (g["pkg_" + key], repo_name(url))
                   for key, url, _, products in remote_packages for prod in products}

def product_dependency(k, n):
    pkg = ""
    if k in product_package:
        pid, repo = product_package[k]
        pkg = f'			package = {pid} /* XCRemoteSwiftPackageReference "{repo}" */;' + NL
    return (f"		{g['dep_' + k]} /* {n} */ = {{" + NL + "			isa = XCSwiftPackageProductDependency;" + NL
            + pkg + f"			productName = {n};" + NL + "		};" + NL)

# (id prefix, name, product type, build settings) for the two test targets.
tests = [
    ("ut", "CrickRoutesTests", "com.apple.product-type.bundle.unit-test", ut),
    ("ui", "CrickRoutesUITests", "com.apple.product-type.bundle.ui-testing", ui),
]
NL = chr(10)

def each(fmt):
    """Formats `fmt` once per test target. Placeholders: {n} name, {<part>} that target's IDs,
    {app} the app target, {proj} the project object."""
    return "".join(fmt.format(n=n, app=g["target"], proj=g["proj"],
                              **{k: g[p + "_" + k] for k in ("product", "group", "target", "cfgs", "debug", "release",
                                                              "sources", "frameworks", "resources", "dep", "proxy")})
                   for p, n, _, _ in tests)

def empty_phase(isa, key, label):
    return "".join(f'''		{g[p + "_" + key]} /* {label} */ = {{
			isa = {isa};
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
''' for p, _, _, _ in tests)

test_targets = "".join(f'''		{g[p + "_target"]} /* {n} */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {g[p + "_cfgs"]} /* Build configuration list for PBXNativeTarget "{n}" */;
			buildPhases = (
				{g[p + "_sources"]} /* Sources */,
				{g[p + "_frameworks"]} /* Frameworks */,
				{g[p + "_resources"]} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				{g[p + "_dep"]} /* PBXTargetDependency */,
			);
			fileSystemSynchronizedGroups = (
				{g[p + "_group"]} /* {n} */,
			);
			name = {n};
			packageProductDependencies = (
			);
			productName = {n};
			productReference = {g[p + "_product"]} /* {n}.xctest */;
			productType = "{ptype}";
		}};
''' for p, n, ptype, _ in tests)

test_configs = "".join(f'''		{g[p + "_debug"]} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{settings}			}};
			name = Debug;
		}};
		{g[p + "_release"]} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{settings}			}};
			name = Release;
		}};
''' for p, n, _, settings in tests)

test_config_lists = "".join(f'''		{g[p + "_cfgs"]} /* Build configuration list for PBXNativeTarget "{n}" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{g[p + "_debug"]} /* Debug */,
				{g[p + "_release"]} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
''' for p, n, _, _ in tests)

proxies = "".join(f'''		{g[p + "_proxy"]} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {g["proj"]} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {g["target"]};
			remoteInfo = CrickRoutes;
		}};
''' for p, _, _, _ in tests)

target_deps = "".join(f'''		{g[p + "_dep"]} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {g["target"]} /* CrickRoutes */;
			targetProxy = {g[p + "_proxy"]} /* PBXContainerItemProxy */;
		}};
''' for p, _, _, _ in tests)

target_attrs = "".join(f'''					{g[p + "_target"]} = {{
						CreatedOnToolsVersion = 27.0;
						TestTargetID = {g["target"]};
					}};
''' for p, _, _, _ in tests)

remote_refs = "".join(f'				{g["pkg_" + key]} /* XCRemoteSwiftPackageReference "{repo_name(url)}" */,' + NL
                      for key, url, _, _ in remote_packages)
remote_sections = "".join(f'''		{g["pkg_" + key]} /* XCRemoteSwiftPackageReference "{repo_name(url)}" */ = {{
			isa = XCRemoteSwiftPackageReference;
			repositoryURL = "{url}";
			requirement = {{
				kind = exactVersion;
				version = {version};
			}};
		}};
''' for key, url, version, _ in remote_packages)

out = f'''// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 77;
	objects = {{

/* Begin PBXBuildFile section */
{lines("		{id_bf} /* {n} in Frameworks */ = {{isa = PBXBuildFile; productRef = {id_dep} /* {n} */; }};" + NL)}/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
{proxies}/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
		{g["app_product"]} /* CrickRoutes.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = CrickRoutes.app; sourceTree = BUILT_PRODUCTS_DIR; }};
{each("		{product} /* {n}.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {n}.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};" + NL)}/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
		{g["app_group"]} /* CrickRoutes */ = {{isa = PBXFileSystemSynchronizedRootGroup; path = CrickRoutes; sourceTree = "<group>"; }};
{each("		{group} /* {n} */ = {{isa = PBXFileSystemSynchronizedRootGroup; path = {n}; sourceTree = \"<group>\"; }};" + NL)}/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
		{g["frameworks_phase"]} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
{lines("				{id_bf} /* {n} in Frameworks */," + NL)}			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
{empty_phase("PBXFrameworksBuildPhase", "frameworks", "Frameworks")}/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{g["main_group"]} = {{
			isa = PBXGroup;
			children = (
				{g["app_group"]} /* CrickRoutes */,
{each("				{group} /* {n} */," + NL)}				{g["products"]} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{g["products"]} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{g["app_product"]} /* CrickRoutes.app */,
{each("				{product} /* {n}.xctest */," + NL)}			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{g["target"]} /* CrickRoutes */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {g["target_cfgs"]} /* Build configuration list for PBXNativeTarget "CrickRoutes" */;
			buildPhases = (
				{g["sources_phase"]} /* Sources */,
				{g["frameworks_phase"]} /* Frameworks */,
				{g["resources_phase"]} /* Resources */,
				{g["script_phase"]} /* Bundle contract */,
				{g["script_gsi"]} /* Cloud sign-in URL types */,
			);
			buildRules = (
			);
			dependencies = (
			);
			fileSystemSynchronizedGroups = (
				{g["app_group"]} /* CrickRoutes */,
			);
			name = CrickRoutes;
			packageProductDependencies = (
{lines("				{id_dep} /* {n} */," + NL)}			);
			productName = CrickRoutes;
			productReference = {g["app_product"]} /* CrickRoutes.app */;
			productType = "com.apple.product-type.application";
		}};
{test_targets}/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{g["proj"]} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2700;
				LastUpgradeCheck = 2700;
				TargetAttributes = {{
					{g["target"]} = {{
						CreatedOnToolsVersion = 27.0;
					}};
{target_attrs}				}};
			}};
			buildConfigurationList = {g["proj_cfgs"]} /* Build configuration list for PBXProject "CrickRoutes" */;
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {g["main_group"]};
			minimizedProjectReferenceProxies = 1;
			packageReferences = (
				{g["pkg_core"]} /* XCLocalSwiftPackageReference "Packages/CRCore" */,
				{g["pkg_design"]} /* XCLocalSwiftPackageReference "Packages/CRDesign" */,
{remote_refs}			);
			preferredProjectObjectVersion = 77;
			productRefGroup = {g["products"]} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{g["target"]} /* CrickRoutes */,
{each("				{target} /* {n} */," + NL)}			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{g["resources_phase"]} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
{empty_phase("PBXResourcesBuildPhase", "resources", "Resources")}/* End PBXResourcesBuildPhase section */

/* Begin PBXShellScriptBuildPhase section */
		{g["script_phase"]} /* Bundle contract */ = {{
			isa = PBXShellScriptBuildPhase;
			alwaysOutOfDate = 1;
			buildActionMask = 2147483647;
			files = (
			);
			inputFileListPaths = (
			);
			inputPaths = (
			);
			name = "Bundle contract";
			outputFileListPaths = (
			);
			outputPaths = (
			);
			runOnlyForDeploymentPostprocessing = 0;
			shellPath = /bin/sh;
			shellScript = "{esc}";
		}};
		{g["script_gsi"]} /* Cloud sign-in URL types */ = {{
			isa = PBXShellScriptBuildPhase;
			alwaysOutOfDate = 1;
			buildActionMask = 2147483647;
			files = (
			);
			inputFileListPaths = (
			);
			inputPaths = (
				"$(TARGET_BUILD_DIR)/$(INFOPLIST_PATH)",
			);
			name = "Cloud sign-in URL types";
			outputFileListPaths = (
			);
			outputPaths = (
			);
			runOnlyForDeploymentPostprocessing = 0;
			shellPath = /bin/sh;
			shellScript = "{gsi_esc}";
		}};
/* End PBXShellScriptBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{g["sources_phase"]} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
{empty_phase("PBXSourcesBuildPhase", "sources", "Sources")}/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
{target_deps}/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
		{g["proj_debug"]} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{proj_debug}			}};
			name = Debug;
		}};
		{g["proj_release"]} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{proj_release}			}};
			name = Release;
		}};
		{g["tgt_debug"]} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{tgt}			}};
			name = Debug;
		}};
		{g["tgt_release"]} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{tgt}			}};
			name = Release;
		}};
{test_configs}/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{g["proj_cfgs"]} /* Build configuration list for PBXProject "CrickRoutes" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{g["proj_debug"]} /* Debug */,
				{g["proj_release"]} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{g["target_cfgs"]} /* Build configuration list for PBXNativeTarget "CrickRoutes" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{g["tgt_debug"]} /* Debug */,
				{g["tgt_release"]} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
{test_config_lists}/* End XCConfigurationList section */

/* Begin XCLocalSwiftPackageReference section */
		{g["pkg_core"]} /* XCLocalSwiftPackageReference "Packages/CRCore" */ = {{
			isa = XCLocalSwiftPackageReference;
			relativePath = Packages/CRCore;
		}};
		{g["pkg_design"]} /* XCLocalSwiftPackageReference "Packages/CRDesign" */ = {{
			isa = XCLocalSwiftPackageReference;
			relativePath = Packages/CRDesign;
		}};
/* End XCLocalSwiftPackageReference section */

/* Begin XCRemoteSwiftPackageReference section */
{remote_sections}/* End XCRemoteSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
{"".join(product_dependency(k, n) for k, n in deps)}/* End XCSwiftPackageProductDependency section */
	}};
	rootObject = {g["proj"]} /* Project object */;
}}
'''

def ref(target, product, name, indent):
    pad = " " * indent
    return (f'{pad}<BuildableReference\n'
            f'{pad}   BuildableIdentifier = "primary"\n'
            f'{pad}   BlueprintIdentifier = "{target}"\n'
            f'{pad}   BuildableName = "{product}"\n'
            f'{pad}   BlueprintName = "{name}"\n'
            f'{pad}   ReferencedContainer = "container:CrickRoutes.xcodeproj">\n'
            f'{pad}</BuildableReference>\n')

# parallelizable = NO: parallel testing clones the simulator (several GB each), and the dev Mac's disk is tight.
testables = "".join(
    '         <TestableReference\n            skipped = "NO"\n            parallelizable = "NO">\n'
    + ref(g[p + "_target"], n + ".xctest", n, 12)
    + '         </TestableReference>\n' for p, n, _, _ in tests)

scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2700"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
{ref(g["target"], "CrickRoutes.app", "CrickRoutes", 12)}         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
{testables}      </Testables>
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
{ref(g["target"], "CrickRoutes.app", "CrickRoutes", 9)}      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
{ref(g["target"], "CrickRoutes.app", "CrickRoutes", 9)}      </BuildableProductRunnable>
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

root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "CrickRoutes.xcodeproj")
os.makedirs(os.path.join(root, "xcshareddata", "xcschemes"), exist_ok=True)
open(os.path.join(root, "project.pbxproj"), "w").write(out)
open(os.path.join(root, "xcshareddata", "xcschemes", "CrickRoutes.xcscheme"), "w").write(scheme)
print("ok", len(out), "bytes pbxproj + shared scheme")
