"""Create a named iOS source archive next to the old archive, without overwriting it."""
from pathlib import Path
import argparse
import hashlib
import zipfile

root = Path(__file__).resolve().parents[1]
destination = root.parent / (root.name + '.zip')
parser = argparse.ArgumentParser()
parser.add_argument('--replace', action='store_true', help='Regenerate only this named parity archive after checking its identity')
options = parser.parse_args()
if destination.exists() and not options.replace:
    raise SystemExit(f'Archive already exists; will not overwrite: {destination}')
if destination.exists():
    with zipfile.ZipFile(destination) as previous:
        assert all(name.startswith(root.name + '/') for name in previous.namelist()), 'Existing archive belongs to another project'
        assert 'DuelRush iOS · Parity' in previous.read(root.name + '/README.md').decode('utf-8'), 'Existing archive is not a parity source bundle'
directories = {'DuelRush', 'DuelRush.xcodeproj', 'Tests', 'StoreMaterials'}
documents = {'README.md', 'WHAT_CHANGED.md', 'PARITY_STATUS.md', 'VERIFICATION.md',
             'DEVICE_TEST_PLAN.md', 'APPLE_SIGN_IN.md', 'GOOGLE_SIGN_IN.md',
             'ASSET_PROVENANCE.md', 'IOS_PRIVACY_NOTES.md', 'UPDATES_2026-11-02.md', 'Package.swift', '.gitignore', '.gitattributes'}
scripts = {'verify-macos.sh', 'verify-source.mjs', 'verify-resources.py',
           'generate-xcode-project.mjs', 'api-contracts.json', 'make-parity-bundle.py',
           'verify-localization.py', 'prepare-localization.py', 'add-feature-files.mjs'}
excluded = {'.git', '.build', 'build', '.gradle', '.tools', 'node_modules', 'xcuserdata', '__pycache__', '.DS_Store'}
files = []
for file in root.rglob('*'):
    if not file.is_file():
        continue
    relative = file.relative_to(root)
    if any(part in excluded for part in relative.parts):
        continue
    if file.is_symlink() or not file.resolve().is_relative_to(root):
        raise SystemExit(f'Unexpected path: {relative}')
    include = relative.parts[0] in directories or relative.as_posix() in documents
    include = include or (len(relative.parts) == 2 and relative.parts[0] == 'scripts' and relative.name in scripts)
    if include:
        files.append((file, relative))
with zipfile.ZipFile(destination, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
    for source, relative in sorted(files, key=lambda item: item[1].as_posix()):
        archive.write(source, root.name + '/' + relative.as_posix())
with zipfile.ZipFile(destination) as archive:
    assert archive.testzip() is None
    for source, relative in files:
        assert hashlib.sha256(archive.read(root.name + '/' + relative.as_posix())).digest() == hashlib.sha256(source.read_bytes()).digest()
    assert root.name + '/DuelRush.xcodeproj/project.pbxproj' in archive.namelist()
    assert not any('/Server/' in name or '/.git/' in name or '/.tools/' in name for name in archive.namelist())
print(f'Source bundle: {destination} ({destination.stat().st_size:,} bytes, {len(files)} files). CRC and every source hash verified.')
