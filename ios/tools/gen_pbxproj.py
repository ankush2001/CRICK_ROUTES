"""Regenerates ios/CrickRoutes.xcodeproj/project.pbxproj (deterministic IDs).

Sources live in a synchronized folder, so adding Swift files never needs this.
Run it only when build settings, packages or phases change:  python3 ios/tools/gen_pbxproj.py
"""
import hashlib, os

def I(name):
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()

g = {k: I("cr-" + k) for k in (
    "app_product app_group main_group products frameworks_phase sources_phase resources_phase script_phase "
    "target target_cfgs proj proj_cfgs proj_debug proj_release tgt_debug tgt_release pkg_core pkg_design "
    "dep_contract dep_domain dep_engines dep_design dep_scoring bf_contract bf_domain bf_engines bf_design bf_scoring").split()}

script = r'''set -euo pipefail
# Bundle the shared contract (fixtures + configs) so the mock engine and domain rules can load them.
# -X strips extended attributes (iCloud-synced sources otherwise break codesigning).
DEST="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/Contract"
mkdir -p "$DEST/fixtures" "$DEST/config"
cp -X "${SRCROOT}/../contract/fixtures/"*.json "$DEST/fixtures/"
cp -X "${SRCROOT}/../contract/config/"*.json "$DEST/config/"
'''
esc = script.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n')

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
				INFOPLIST_KEY_CFBundleDisplayName = "Crick Routes";
				INFOPLIST_KEY_NSCameraUsageDescription = "Record your batting so Crick Routes can analyse each delivery, and scan Crick Routes QR codes to add teams and matches. Video stays private to you.";
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;
				LD_RUNPATH_SEARCH_PATHS = ("$(inherited)", "@executable_path/Frameworks", );
				MARKETING_VERSION = 0.1;
				PRODUCT_BUNDLE_IDENTIFIER = app.crickroutes.ios;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_APPROACHABLE_CONCURRENCY = YES;
				SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor;
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = 1;
'''
deps = [("contract", "CRContract"), ("domain", "CRDomain"), ("engines", "CREngines"), ("scoring", "CRScoring"), ("design", "CRDesign")]

def lines(fmt):
    return "".join(fmt.format(id_bf=g["bf_" + k], id_dep=g["dep_" + k], n=n) for k, n in deps)

out = f'''// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 77;
	objects = {{

/* Begin PBXBuildFile section */
{lines("		{id_bf} /* {n} in Frameworks */ = {{isa = PBXBuildFile; productRef = {id_dep} /* {n} */; }};\n")}/* End PBXBuildFile section */

/* Begin PBXFileReference section */
		{g["app_product"]} /* CrickRoutes.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = CrickRoutes.app; sourceTree = BUILT_PRODUCTS_DIR; }};
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
		{g["app_group"]} /* CrickRoutes */ = {{isa = PBXFileSystemSynchronizedRootGroup; path = CrickRoutes; sourceTree = "<group>"; }};
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
		{g["frameworks_phase"]} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
{lines("				{id_bf} /* {n} in Frameworks */,\n")}			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{g["main_group"]} = {{
			isa = PBXGroup;
			children = (
				{g["app_group"]} /* CrickRoutes */,
				{g["products"]} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{g["products"]} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{g["app_product"]} /* CrickRoutes.app */,
			);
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
{lines("				{id_dep} /* {n} */,\n")}			);
			productName = CrickRoutes;
			productReference = {g["app_product"]} /* CrickRoutes.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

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
				}};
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
			);
			preferredProjectObjectVersion = 77;
			productRefGroup = {g["products"]} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{g["target"]} /* CrickRoutes */,
			);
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
/* End PBXResourcesBuildPhase section */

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
/* End PBXShellScriptBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{g["sources_phase"]} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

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
/* End XCBuildConfiguration section */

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
/* End XCConfigurationList section */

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

/* Begin XCSwiftPackageProductDependency section */
{lines("		{id_dep} /* {n} */ = {{" + chr(10) + "			isa = XCSwiftPackageProductDependency;" + chr(10) + "			productName = {n};" + chr(10) + "		}};" + chr(10))}/* End XCSwiftPackageProductDependency section */
	}};
	rootObject = {g["proj"]} /* Project object */;
}}
'''
p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "CrickRoutes.xcodeproj")
os.makedirs(p, exist_ok=True)
open(p + "/project.pbxproj", "w").write(out)
print("ok", len(out))
