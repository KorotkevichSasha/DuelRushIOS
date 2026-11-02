"""Merge the reviewed iOS message translations into the imported Android dictionary."""
import json
import re
import xml.etree.ElementTree as ET
from pathlib import Path

root = Path(__file__).resolve().parents[1]
path = root / 'DuelRush/Resources/Localization.json'
data = json.loads(path.read_text(encoding='utf-8'))
missing = json.loads((root / 'scripts/localization-missing.json').read_text(encoding='utf-8'))
seen = set()
for line in (root / 'scripts/ios-translations.tsv').read_text(encoding='utf-8').splitlines():
    cells = line.split('|')
    assert len(cells) == 5, line
    index = int(cells[0])
    assert index not in seen, index
    seen.add(index)
    key = missing[index]
    placeholders = sorted(re.findall(r'\{\d+\}', key))
    for language, value in zip(['en', 'tr', 'es', 'pt'], cells[1:]):
        assert sorted(re.findall(r'\{\d+\}', value)) == placeholders, (index, language)
        data[language][key] = value
assert seen == set(range(len(missing)))
android = root.parent / 'DuelingoFront/app/src/main/res'
if android.exists():
    def tips(suffix):
        return [''.join(item.itertext()).replace("\\'", "'") for item in ET.parse(android / f'values{suffix}/daily_tips.xml').findall('.//item')]
    original = tips('')
    for language in data:
        translated = tips('-' + language)
        assert len(original) == len(translated)
        data[language].update(zip(original, translated))
path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(f'Merged {len(seen)} iOS messages in four languages.')
