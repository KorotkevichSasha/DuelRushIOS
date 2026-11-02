"""One-time migration helper: extract Swift UI messages without touching interpolation expressions.

Run with --apply only on unwrapped Russian UI sources. The checked-in inventory is the
translation source; subsequent edits should use L10n.text directly and update the JSON.
Android content dictionaries and matching UI translations are imported read-only.
"""
import json
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ANDROID = ROOT.parent / 'DuelingoFront/app/src/main'
keys = set()

def literal(source, start):
    i = start + 1
    chunks = []
    plain = ''
    while i < len(source):
        if source[i:i+2] == '\\(':
            chunks.append(('literal', plain)); plain = ''
            begin = i + 2; i = begin; depth = 1
            while depth:
                if source[i] == '"':
                    _, i, _ = literal(source, i)
                    continue
                if source[i] == '(': depth += 1
                elif source[i] == ')': depth -= 1
                i += 1
            chunks.append(('expression', source[begin:i-1]))
        elif source[i] == '\\':
            plain += source[i:i+2]; i += 2
        elif source[i] == '"':
            chunks.append(('literal', plain))
            key = ''; args = 0
            for kind, value in chunks:
                if kind == 'literal':
                    key += json.loads('"' + value + '"')
                else:
                    key += '{' + str(args) + '}'; args += 1
            return chunks, i + 1, key
        else:
            plain += source[i]; i += 1
    raise ValueError('Unclosed string')

def migrate(source):
    out = ''; i = 0
    while i < len(source):
        if source[i:i+2] == '//':
            end = source.find('\n', i)
            if end < 0: return out + source[i:]
            out += source[i:end+1]; i = end+1
        elif source[i:i+2] == '/*':
            end = source.index('*/', i) + 2
            out += source[i:end]; i = end
        elif source[i] == '"':
            chunks, end, key = literal(source, i)
            rebuilt = '"' + ''.join(value if kind == 'literal' else '\\(' + migrate(value) + ')' for kind, value in chunks) + '"'
            if re.search('[А-Яа-яЁё]', key):
                keys.add(key)
                rebuilt = 'L10n.text(' + rebuilt + ')'
            out += rebuilt; i = end
        else:
            out += source[i]; i += 1
    return out

if __name__ == '__main__':
    files = [*ROOT.glob('DuelRush/Views/*.swift'), *ROOT.glob('DuelRush/App/*.swift'), *ROOT.glob('DuelRush/Services/*.swift')]
    files += [ROOT / ('DuelRush/Core/' + name) for name in ['APIClient.swift', 'WordReviewGrade.swift', 'OfflineDuelRules.swift', 'LearningProgress.swift', 'CommercePreview.swift']]
    for file in files:
        if file.name == 'FeaturePreviewView.swift': continue
        text = migrate(file.read_text(encoding='utf-8'))
        if '--apply' in sys.argv: file.write_text(text, encoding='utf-8')

    dictionaries = {lang: json.loads((ANDROID / f'assets/localization/{lang}.json').read_text(encoding='utf-8')) for lang in ['en', 'tr', 'es', 'pt']}
    android = {}
    for lang in ['ru', 'en', 'tr', 'es', 'pt']:
        suffix = '' if lang == 'ru' else '-' + lang
        xml = ET.parse(ANDROID / f'res/values{suffix}/strings.xml')
        android[lang] = {s.attrib['name']: ''.join(s.itertext()).replace("\\'", "'").replace('\\n', '\n') for s in xml.findall('string')}
    by_russian = {value: name for name, value in android['ru'].items()}
    missing = []
    for key in sorted(keys):
        name = by_russian.get(key)
        if name and all(name in android[lang] for lang in dictionaries):
            for lang in dictionaries: dictionaries[lang][key] = android[lang][name]
        elif not all(key in dictionaries[lang] for lang in dictionaries): missing.append(key)
    (ROOT / 'scripts/localization-keys.json').write_text(json.dumps(sorted(keys), ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    (ROOT / 'DuelRush/Resources/Localization.json').write_text(json.dumps(dictionaries, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    (ROOT / 'scripts/localization-missing.json').write_text(json.dumps(missing, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'{len(keys)} UI messages, {len(missing)} require iOS-specific translations')
