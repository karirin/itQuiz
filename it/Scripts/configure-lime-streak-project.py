#!/usr/bin/env python3
"""Add the widget extension without reserializing unrelated Xcode project changes."""
from pathlib import Path
import json
import plistlib
import re
import subprocess
import uuid

app_root = Path(__file__).resolve().parents[1]
path = app_root.parent / 'it.xcodeproj/project.pbxproj'
source = path.read_text()
if '/* Lime Streak integration */' in source:
    print('Lime Streak target is already configured.')
    raise SystemExit(0)
project = json.loads(subprocess.check_output(['plutil', '-convert', 'json', '-o', '-', str(path)]))
objects = project['objects']
root_id = project['rootObject']
app_id = next(k for k, v in objects.items() if v.get('isa') == 'PBXNativeTarget' and v.get('name') == 'it')
app = objects[app_id]
it_group = next(k for k, v in objects.items() if v.get('isa') == 'PBXGroup' and v.get('path') == 'it')
app_group = next(k for k, v in objects.items() if v.get('isa') == 'PBXGroup' and v.get('path') == 'App')
sources_id = next(k for k in app['buildPhases'] if objects[k]['isa'] == 'PBXSourcesBuildPhase')
resources_id = next(k for k in app['buildPhases'] if objects[k]['isa'] == 'PBXResourcesBuildPhase')
app_settings = objects[objects[app['buildConfigurationList']]['buildConfigurations'][0]]['buildSettings']
definitions = []

def new_id(): return uuid.uuid4().hex[:24].upper()

def define(identifier, name, body):
    definitions.append(f'\t\t{identifier} /* {name} */ = {{ {body} }};')

def quote(value): return json.dumps(str(value), ensure_ascii=False)

def edit_object(identifier, operation):
    global source
    pattern = re.compile(r'(?m)^\t\t' + re.escape(identifier) + r' /\*[^\n]+\*/ = \{\n')
    match = pattern.search(source)
    assert match, identifier
    end = source.index('\n\t\t};', match.end()) + len('\n\t\t};')
    source = source[:match.start()] + operation(source[match.start():end]) + source[end:]

def append_list(identifier, key, item):
    def update(text):
        pattern = re.compile(r'(' + re.escape(key) + r' = \()(.*?)(\);)', re.S)
        match = pattern.search(text)
        assert match, (identifier, key)
        entries = match.group(2)
        if not entries.strip(): entries = '\n\t\t\t'
        return text[:match.start()] + match.group(1) + entries.rstrip() + '\n\t\t\t\t' + item + ',\n\t\t\t' + match.group(3) + text[match.end():]
    edit_object(identifier, update)

def file_ref(name, file_type, file_path=None):
    identifier = new_id()
    define(identifier, name, f'isa = PBXFileReference; lastKnownFileType = {file_type}; path = {quote(file_path or name)}; sourceTree = "<group>";')
    return identifier

def build_file(file_id, name, settings=''):
    identifier = new_id()
    define(identifier, name, f'isa = PBXBuildFile; fileRef = {file_id}; {settings}')
    return identifier

main_privacy = file_ref('PrivacyInfo.xcprivacy', 'text.xml')
append_list(it_group, 'children', main_privacy + ' /* PrivacyInfo.xcprivacy */')
append_list(resources_id, 'files', build_file(main_privacy, 'PrivacyInfo.xcprivacy in Resources'))

shared_group, extension_group, target_id = new_id(), new_id(), new_id()
extension_sources, extension_resources, extension_frameworks = new_id(), new_id(), new_id()
extension_source_files, extension_resource_files, shared_children = [], [], []
for name in ['LimeStreakModel.swift', 'LimeStreakAttributes.swift', 'LimeStreakViews.swift']:
    reference = file_ref(name, 'sourcecode.swift')
    shared_children.append(reference)
    append_list(sources_id, 'files', build_file(reference, f'{name} in Sources'))
    extension_source_files.append(build_file(reference, f'{name} in Sources'))
assets = file_ref('LimeStreakAssets.xcassets', 'folder.assetcatalog')
shared_children.append(assets)
append_list(resources_id, 'files', build_file(assets, 'LimeStreakAssets.xcassets in Resources'))
extension_resource_files.append(build_file(assets, 'LimeStreakAssets.xcassets in Resources'))
define(shared_group, 'LimeStreakShared', f'isa = PBXGroup; children = ({", ".join(shared_children)},); path = LimeStreakShared; sourceTree = "<group>";')
append_list(it_group, 'children', shared_group + ' /* LimeStreakShared */')

for name in ['LimeStreakService.swift', 'LimeStreakSettingsView.swift']:
    reference = file_ref(name, 'sourcecode.swift')
    append_list(app_group, 'children', reference + f' /* {name} */')
    append_list(sources_id, 'files', build_file(reference, f'{name} in Sources'))

extension_source = file_ref('LimeStreakWidgets.swift', 'sourcecode.swift')
extension_plist = file_ref('Info.plist', 'text.plist.xml')
extension_entitlements = file_ref('LimeStreakWidgets.entitlements', 'text.plist.entitlements')
extension_source_files.append(build_file(extension_source, 'LimeStreakWidgets.swift in Sources'))
extension_privacy = file_ref('PrivacyInfo.xcprivacy', 'text.xml')
extension_resource_files.append(build_file(extension_privacy, 'PrivacyInfo.xcprivacy in Resources'))
define(extension_group, 'LimeStreakWidgets', f'isa = PBXGroup; children = ({extension_source}, {extension_plist}, {extension_entitlements}, {extension_privacy},); path = LimeStreakWidgets; sourceTree = "<group>";')
append_list(it_group, 'children', extension_group + ' /* LimeStreakWidgets */')

for identifier, name, kind, files in [(extension_sources, 'Sources', 'PBXSourcesBuildPhase', extension_source_files),
                                     (extension_resources, 'Resources', 'PBXResourcesBuildPhase', extension_resource_files),
                                     (extension_frameworks, 'Frameworks', 'PBXFrameworksBuildPhase', [])]:
    define(identifier, name, f'isa = {kind}; buildActionMask = 2147483647; files = ({", ".join(files)}{"," if files else ""}); runOnlyForDeploymentPostprocessing = 0;')

configs = []
for name in ['Debug', 'Release']:
    identifier = new_id(); configs.append(identifier)
    settings = {'APPLICATION_EXTENSION_API_ONLY': 'YES', 'CODE_SIGN_ENTITLEMENTS': 'it/LimeStreakWidgets/LimeStreakWidgets.entitlements',
                'CODE_SIGN_STYLE': 'Automatic', 'CURRENT_PROJECT_VERSION': app_settings['CURRENT_PROJECT_VERSION'],
                'DEVELOPMENT_TEAM': app_settings['DEVELOPMENT_TEAM'], 'GENERATE_INFOPLIST_FILE': 'YES',
                'INFOPLIST_FILE': 'it/LimeStreakWidgets/Info.plist', 'INFOPLIST_KEY_CFBundleDisplayName': 'ライムの連続記録',
                'IPHONEOS_DEPLOYMENT_TARGET': '16.1', 'MARKETING_VERSION': app_settings['MARKETING_VERSION'],
                'PRODUCT_BUNDLE_IDENTIFIER': 'Swift-Beginners-app.it.LimeStreakWidgets', 'PRODUCT_NAME': '$(TARGET_NAME)',
                'SKIP_INSTALL': 'YES', 'SWIFT_VERSION': '5.0', 'TARGETED_DEVICE_FAMILY': '1,2',
                'SWIFT_EMIT_LOC_STRINGS': 'YES', 'SUPPORTS_MACCATALYST': 'NO'}
    if name == 'Debug': settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG'
    body = ' '.join(f'{key} = {quote(value)};' for key, value in settings.items())
    define(identifier, name, f'isa = XCBuildConfiguration; buildSettings = {{ {body} }}; name = {name};')
config_list = new_id()
define(config_list, 'LimeStreakWidgets configuration list', f'isa = XCConfigurationList; buildConfigurations = ({", ".join(configs)},); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
product = new_id()
define(product, 'LimeStreakWidgets.appex', 'isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = LimeStreakWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR;')
append_list(objects[root_id]['productRefGroup'], 'children', product + ' /* LimeStreakWidgets.appex */')
define(target_id, 'LimeStreakWidgets', f'isa = PBXNativeTarget; buildConfigurationList = {config_list}; buildPhases = ({extension_sources}, {extension_frameworks}, {extension_resources},); buildRules = (); dependencies = (); name = LimeStreakWidgets; productName = LimeStreakWidgets; productReference = {product}; productType = "com.apple.product-type.app-extension";')
append_list(root_id, 'targets', target_id + ' /* LimeStreakWidgets */')

copy_phase, proxy, dependency = new_id(), new_id(), new_id()
embed = build_file(product, 'LimeStreakWidgets.appex in Embed App Extensions', 'settings = {ATTRIBUTES = (RemoveHeadersOnCopy,);};')
define(copy_phase, 'Embed App Extensions', f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = ({embed},); name = "Embed App Extensions"; runOnlyForDeploymentPostprocessing = 0;')
define(proxy, 'LimeStreakWidgets proxy', f'isa = PBXContainerItemProxy; containerPortal = {root_id}; proxyType = 1; remoteGlobalIDString = {target_id}; remoteInfo = LimeStreakWidgets;')
define(dependency, 'LimeStreakWidgets dependency', f'isa = PBXTargetDependency; target = {target_id}; targetProxy = {proxy};')
append_list(app_id, 'buildPhases', copy_phase + ' /* Embed App Extensions */')
# Crashlytics reads the final Info.plist/dSYM; embedding after that script makes an archive cycle.
first_script = next((phase for phase in app['buildPhases'] if objects[phase]['isa'] == 'PBXShellScriptBuildPhase'), None)
if first_script:
    def order_embed_before_script(block):
        embed_line = re.search(r'(?m)^[ \t]*' + copy_phase + r'[^\n]*\n', block)
        assert embed_line
        line = embed_line.group()
        block = block[:embed_line.start()] + block[embed_line.end():]
        script_line = re.search(r'(?m)^[ \t]*' + first_script + r'[^\n]*\n', block)
        assert script_line
        return block[:script_line.start()] + line + block[script_line.start():]
    edit_object(app_id, order_embed_before_script)

append_list(app_id, 'dependencies', dependency + ' /* LimeStreakWidgets dependency */')

source = source.replace('SystemCapabilities = {\n', 'SystemCapabilities = {\n\t\t\t\t\t\t\tcom.apple.ApplicationGroups.iOS = {enabled = 1;};\n', 1)
marker = '\n\t};\n\trootObject = '
assert marker in source
source = source.replace(marker, '\n/* Lime Streak integration */\n' + '\n'.join(definitions) + '\n' + marker, 1)
path.write_text(source)
subprocess.run(['plutil', '-lint', str(path)], check=True)

for file_name in ['Info.plist', 'it.entitlements']:
    file = app_root / file_name
    data = plistlib.loads(file.read_bytes())
    if file_name == 'Info.plist':
        data['NSSupportsLiveActivities'] = True
        schemes = data.setdefault('CFBundleURLTypes', [])
        if not any('itquest' in item.get('CFBundleURLSchemes', []) for item in schemes):
            schemes.append({'CFBundleURLName': 'itquest.streak', 'CFBundleURLSchemes': ['itquest'], 'CFBundleTypeRole': 'Editor'})
    else:
        groups = data.setdefault('com.apple.security.application-groups', [])
        if 'group.Swift-Beginners-app.it.streak' not in groups: groups.append('group.Swift-Beginners-app.it.streak')
    file.write_bytes(plistlib.dumps(data, sort_keys=False))
scheme = app_root.parent / 'it.xcodeproj/xcshareddata/xcschemes/LimeStreakWidgets.xcscheme'
scheme.parent.mkdir(parents=True, exist_ok=True)
scheme.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2650" version="1.3"><BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_id}" BuildableName="LimeStreakWidgets.appex" BlueprintName="LimeStreakWidgets" ReferencedContainer="container:it.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction><TestAction buildConfiguration="Debug" shouldUseLaunchSchemeArgsEnv="YES"/><LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.PosixSpawn" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES"/><AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/></Scheme>''')
print('Configured LimeStreakWidgets and shared app-group assets, models and views.')
