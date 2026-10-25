import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const id = (name) => crypto.createHash('sha256').update(name).digest('hex').slice(0, 24).toUpperCase();
const quote = (text) => JSON.stringify(text);
const walk = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap(entry => {
  const file = path.join(dir, entry.name);
  return entry.isDirectory() ? walk(file) : [file];
});
const sources = walk(path.join(root, 'DuelRush')).filter(f => f.endsWith('.swift')).map(f => path.relative(root, f).replaceAll('\\', '/')).sort();
const resources = ['DuelRush/Resources/Assets.xcassets', 'DuelRush/Resources/offline-questions.json', 'DuelRush/Resources/daily-tips.json', 'DuelRush/Resources/PrivacyInfo.xcprivacy', ...['ui_tap', 'ui_correct', 'ui_incorrect', 'ui_reward'].map(name => `DuelRush/Resources/${name}.wav`)];
for (const file of resources) if (!fs.existsSync(path.join(root, file))) throw new Error(`Missing resource: ${file}. Run prepare-assets.py first.`);
const info = 'DuelRush/Resources/Info.plist';
const settingsFiles = ['DuelRush/Resources/SignIn.xcconfig', 'DuelRush/Resources/DuelRush.entitlements'];
const objects = [];
function add(key, value) { objects.push(`\t\t${id(key)} = { ${value} };`); }
for (const file of [...sources, ...resources, info, ...settingsFiles]) {
  const type = file.endsWith('.swift') ? 'sourcecode.swift' : file.endsWith('.xcassets') ? 'folder.assetcatalog' : file.endsWith('.json') ? 'text.json' : file.endsWith('.wav') ? 'audio.wav' : file.endsWith('.xcconfig') ? 'text.xcconfig' : 'text.xml';
  add(`ref:${file}`, `isa = PBXFileReference; lastKnownFileType = ${type}; path = ${quote(file)}; sourceTree = "<group>";`);
  if (file !== info && !settingsFiles.includes(file)) add(`build:${file}`, `isa = PBXBuildFile; fileRef = ${id(`ref:${file}`)};`);
}
add('product', 'isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = DuelRush.app; sourceTree = BUILT_PRODUCTS_DIR;');
add('mainGroup', `isa = PBXGroup; children = (${id('sourceGroup')}, ${id('productsGroup')}); sourceTree = "<group>";`);
add('sourceGroup', `isa = PBXGroup; children = (${[...sources, ...resources, info, ...settingsFiles].map(f => id(`ref:${f}`)).join(', ')}); name = DuelRush; sourceTree = "<group>";`);
add('productsGroup', `isa = PBXGroup; children = (${id('product')}); name = Products; sourceTree = "<group>";`);
add('sourcesPhase', `isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (${sources.map(f => id(`build:${f}`)).join(', ')}); runOnlyForDeploymentPostprocessing = 0;`);
add('resourcesPhase', `isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (${resources.map(f => id(`build:${f}`)).join(', ')}); runOnlyForDeploymentPostprocessing = 0;`);
add('googlePackage', 'isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/google/GoogleSignIn-iOS"; requirement = { kind = exactVersion; version = 9.0.0; };');
for (const product of ['GoogleSignIn', 'GoogleSignInSwift']) {
  add(`package:${product}`, `isa = XCSwiftPackageProductDependency; package = ${id('googlePackage')}; productName = ${product};`);
  add(`link:${product}`, `isa = PBXBuildFile; productRef = ${id(`package:${product}`)};`);
}
add('frameworksPhase', `isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (${id('link:GoogleSignIn')}, ${id('link:GoogleSignInSwift')}); runOnlyForDeploymentPostprocessing = 0;`);
add('target', `isa = PBXNativeTarget; buildConfigurationList = ${id('targetConfigs')}; buildPhases = (${id('sourcesPhase')}, ${id('frameworksPhase')}, ${id('resourcesPhase')}); buildRules = (); dependencies = (); packageProductDependencies = (${id('package:GoogleSignIn')}, ${id('package:GoogleSignInSwift')}); name = DuelRush; productName = DuelRush; productReference = ${id('product')}; productType = "com.apple.product-type.application";`);
add('project', `isa = PBXProject; attributes = { BuildIndependentTargetsInParallel = YES; LastUpgradeCheck = 2600; TargetAttributes = { ${id('target')} = { CreatedOnToolsVersion = 26.0; }; }; }; buildConfigurationList = ${id('projectConfigs')}; compatibilityVersion = "Xcode 14.0"; developmentRegion = ru; hasScannedForEncodings = 0; knownRegions = (ru, en, Base); mainGroup = ${id('mainGroup')}; productRefGroup = ${id('productsGroup')}; projectDirPath = ""; projectRoot = ""; packageReferences = (${id('googlePackage')}); targets = (${id('target')});`);
for (const configuration of ['Debug', 'Release']) {
  const debug = configuration === 'Debug';
  add(`project:${configuration}`, `isa = XCBuildConfiguration; buildSettings = { CLANG_ENABLE_MODULES = YES; CLANG_ENABLE_OBJC_ARC = YES; SDKROOT = iphoneos; IPHONEOS_DEPLOYMENT_TARGET = 17.0; SWIFT_VERSION = 5.0; SWIFT_STRICT_CONCURRENCY = targeted; DEBUG_INFORMATION_FORMAT = ${debug ? 'dwarf' : '"dwarf-with-dsym"'}; ENABLE_TESTABILITY = ${debug ? 'YES' : 'NO'}; SWIFT_OPTIMIZATION_LEVEL = ${debug ? '"-Onone"' : '"-O"'}; SWIFT_COMPILATION_MODE = ${debug ? 'singlefile' : 'wholemodule'}; }; name = ${configuration};`);
  add(`target:${configuration}`, `isa = XCBuildConfiguration; baseConfigurationReference = ${id('ref:DuelRush/Resources/SignIn.xcconfig')}; buildSettings = { ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon; CODE_SIGN_STYLE = Automatic; CODE_SIGN_ENTITLEMENTS = "DuelRush/Resources/DuelRush.entitlements"; CURRENT_PROJECT_VERSION = 2; GENERATE_INFOPLIST_FILE = NO; INFOPLIST_FILE = ${quote(info)}; MARKETING_VERSION = 1.1.0; PRODUCT_BUNDLE_IDENTIFIER = com.duelrush.app; PRODUCT_NAME = "$(TARGET_NAME)"; SUPPORTED_PLATFORMS = "iphoneos iphonesimulator"; SUPPORTS_MACCATALYST = NO; TARGETED_DEVICE_FAMILY = "1,2"; SWIFT_EMIT_LOC_STRINGS = YES; SWIFT_ACTIVE_COMPILATION_CONDITIONS = ${debug ? 'DEBUG' : '""'}; }; name = ${configuration};`);
}
for (const level of ['project', 'target']) {
  add(`${level}Configs`, `isa = XCConfigurationList; buildConfigurations = (${id(`${level}:Debug`)}, ${id(`${level}:Release`)}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;`);
}
// Read the generated project only from this separately named working copy.
const project = path.join(root, 'DuelRush.xcodeproj');
fs.mkdirSync(project, { recursive: true });
const sections = new Map();
for (const object of objects) {
  const type = object.match(/isa = (\w+);/)[1];
  if (!sections.has(type)) sections.set(type, []);
  sections.get(type).push(object);
}
const serializedObjects = [...sections].map(([type, entries]) =>
  `/* Begin ${type} section */\n${entries.join('\n')}\n/* End ${type} section */`
).join('\n\n').replace(/\(([^()]+)\)/g, (match, contents) => {
  // OpenStep PBX arrays use a trailing comma; preserve quoted build setting expressions.
  if (contents.includes('$') || contents === 'TARGET_NAME' || contents.trim().endsWith(',')) return match;
  return `(${contents},)`;
});
fs.writeFileSync(path.join(project, 'project.pbxproj'), `// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {};\n\tobjectVersion = 56;\n\tobjects = {\n${serializedObjects}\n\t};\n\trootObject = ${id('project')};\n}\n`);
const schemePath = path.join(project, 'xcshareddata', 'xcschemes');
fs.mkdirSync(schemePath, { recursive: true });
const reference = `<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="${id('target')}" BuildableName="DuelRush.app" BlueprintName="DuelRush" ReferencedContainer="container:DuelRush.xcodeproj"/>`;
fs.writeFileSync(path.join(schemePath, 'DuelRush.xcscheme'), `<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">${reference}</BuildActionEntry></BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables/></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">${reference}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">${reference}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
`);
console.log(`Generated DuelRush.xcodeproj with ${sources.length} Swift sources and ${resources.length} resources.`);
