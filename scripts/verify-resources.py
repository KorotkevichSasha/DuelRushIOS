"""Validate release resources without importing any original project or changing files."""
from pathlib import Path
import json
import plistlib
import struct
import re
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]
resources = root / 'DuelRush/Resources'
for shell_script in list((root / 'scripts').glob('*.sh')):
    assert b'\r\n' not in shell_script.read_bytes(), f'Mac/Linux script has Windows line endings: {shell_script.name}'
# plistlib silently accepts duplicate keys; reject ambiguous build configuration.
for plist_path in [resources / 'Info.plist', resources / 'DuelRush.entitlements']:
    for dictionary in ET.parse(plist_path).iter('dict'):
        keys = [child.text for child in dictionary if child.tag == 'key']
        assert len(keys) == len(set(keys)), f'Duplicate plist key in {plist_path.name}'
config = dict(re.findall(r'^([A-Z_]+)\s*=\s*(.*?)\s*$',
                         (resources / 'SignIn.xcconfig').read_text(encoding='utf-8'), re.M))
client = config.get('GOOGLE_IOS_CLIENT_ID', '')
assert re.fullmatch(r'\d+-[a-z0-9]+\.apps\.googleusercontent\.com', client), 'Missing or invalid iOS Google client ID'
assert config.get('GOOGLE_REVERSED_CLIENT_ID') == '.'.join(reversed(client.split('.'))), 'Google callback scheme does not match client ID'
with (resources / 'Info.plist').open('rb') as stream:
    info = plistlib.load(stream)
for key in ['CFBundleIdentifier', 'CFBundleExecutable', 'CFBundleShortVersionString',
            'NSMicrophoneUsageDescription', 'NSSpeechRecognitionUsageDescription']:
    assert info.get(key), f'Missing Info.plist key: {key}'
assert info['ITSAppUsesNonExemptEncryption'] is False
assert info['GIDClientID'] == '$(GOOGLE_IOS_CLIENT_ID)'
assert info['CFBundleURLTypes'][0]['CFBundleURLSchemes'] == ['$(GOOGLE_REVERSED_CLIENT_ID)']
assert info['GIDServerClientID'].endswith('.apps.googleusercontent.com')
project = (root / 'DuelRush.xcodeproj/project.pbxproj').read_text(encoding='utf-8')
config_ref = re.search(r'([A-F0-9]{24})(?: /\*[^\n]*?\*/)? = \{\s*isa = PBXFileReference;[^\n]*path = "?DuelRush/Resources/SignIn.xcconfig"?', project)
assert config_ref, 'Missing Xcode configuration file reference'
assert len(re.findall('baseConfigurationReference = ' + config_ref.group(1) + r'(?: /\*.*?\*/)?;', project)) == 2, 'Both build configurations must use SignIn.xcconfig'
with (resources / 'PrivacyInfo.xcprivacy').open('rb') as stream:
    privacy = plistlib.load(stream)
assert privacy['NSPrivacyTracking'] is False
assert not privacy['NSPrivacyTrackingDomains']
assert any(entry['NSPrivacyAccessedAPIType'] == 'NSPrivacyAccessedAPICategoryUserDefaults'
           and 'CA92.1' in entry['NSPrivacyAccessedAPITypeReasons']
           for entry in privacy['NSPrivacyAccessedAPITypes'])
catalog = resources / 'Assets.xcassets'
for manifest in catalog.glob('*/Contents.json'):
    for image in json.loads(manifest.read_text())['images']:
        if 'filename' in image:
            assert (manifest.parent / image['filename']).is_file(), f'Missing asset: {manifest}'
icon = (catalog / 'AppIcon.appiconset/AppIcon.png').read_bytes()
assert icon[:8] == b'\x89PNG\r\n\x1a\n'
width, height, depth, colour = struct.unpack('>IIBB', icon[16:26])
assert (width, height) == (1024, 1024) and depth == 8 and colour == 2, 'Icon must be 1024px opaque RGB'
assert len(list(catalog.glob('avatar_*.imageset'))) == 14
tips = json.loads((resources / 'daily-tips.json').read_text(encoding='utf-8'))
assert len(tips) > 0
print('Resources: valid plists, permissions, privacy structure, image references, 14 avatars, opaque 1024px icon and daily tips.')
