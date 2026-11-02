// Add new files without regenerating signing, schemes or the contributor's Xcode settings.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const require = createRequire(path.join(process.env.DUELRUSH_TOOLS ?? path.join(root, '.tools'), 'package.json'));
const project = require('xcode').project(path.join(root, 'DuelRush.xcodeproj/project.pbxproj'));
project.parseSync();
const target = project.getFirstTarget().uuid;
const group = project.getFirstProject().firstProject.mainGroup;
const existing = new Set(Object.values(project.pbxFileReferenceSection()).filter(v => typeof v === 'object').map(v => v.path?.replace(/^"|"$/g, '')));
for (const file of ['DuelRush/Core/Localization.swift', 'DuelRush/Core/WordReviewGrade.swift', 'DuelRush/Views/WordReviewView.swift']) {
    if (!existing.has(file)) project.addSourceFile(file, { target }, group);
}
for (const resource of ['DuelRush/Resources/Localization.json', 'DuelRush/Resources/InfoPlist.xcstrings']) {
if (!existing.has(resource)) {
    const fileRef = project.generateUuid(), buildRef = project.generateUuid();
    const objects = project.hash.project.objects;
    const name = path.basename(resource);
    objects.PBXFileReference[fileRef] = { isa: 'PBXFileReference', lastKnownFileType: resource.endsWith('.xcstrings') ? 'text.json.xcstrings' : 'text.json', path: JSON.stringify(resource), sourceTree: '"<group>"' };
    objects.PBXFileReference[fileRef + '_comment'] = name;
    objects.PBXBuildFile[buildRef] = { isa: 'PBXBuildFile', fileRef, fileRef_comment: name };
    objects.PBXBuildFile[buildRef + '_comment'] = name + ' in Resources';
    objects.PBXGroup[group].children.push({ value: fileRef, comment: name });
    Object.values(objects.PBXResourcesBuildPhase).find(v => typeof v === 'object').files.push({ value: buildRef, comment: name + ' in Resources' });
}
}
project.getFirstProject().firstProject.knownRegions = ['ru', 'en', 'tr', 'es', 'pt', 'Base'];
fs.writeFileSync(project.filepath, project.writeSync());
console.log('Feature files added; existing build and signing settings preserved.');
