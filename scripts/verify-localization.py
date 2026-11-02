"""Verify complete UI coverage, interpolation safety and Android content imports."""
import importlib.util
import json
import re
from pathlib import Path

root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('extract_messages', root / 'scripts/prepare-localization.py')
extract = importlib.util.module_from_spec(spec)
spec.loader.exec_module(extract)
files = [*root.glob('DuelRush/Views/*.swift'), *root.glob('DuelRush/App/*.swift'), *root.glob('DuelRush/Services/*.swift')]
files += [root / ('DuelRush/Core/' + name) for name in ['APIClient.swift', 'WordReviewGrade.swift', 'OfflineDuelRules.swift', 'CommercePreview.swift']]
for file in files:
    if file.name != 'FeaturePreviewView.swift': extract.migrate(file.read_text(encoding='utf-8'))
keys = extract.keys
data = json.loads((root / 'DuelRush/Resources/Localization.json').read_text(encoding='utf-8'))
assert set(data) == {'en', 'tr', 'es', 'pt'}
for language, translations in data.items():
    for tip in json.loads((root / 'DuelRush/Resources/daily-tips.json').read_text(encoding='utf-8')):
        assert tip in translations, (language, 'daily tip', tip)
    for key in keys:
        assert key in translations and translations[key], (language, 'missing', key)
        assert sorted(re.findall(r'\{\d+\}', key)) == sorted(re.findall(r'\{\d+\}', translations[key])), (language, 'placeholders', key)
        assert not re.search('[А-Яа-яЁё]', translations[key]), (language, 'Russian UI', key)
    assert len(translations) >= len(keys) + 100, 'Missing bundled learning content'
print(f'Localization: {len(keys)} UI messages covered in EN/TR/ES/PT; RU source fallback; placeholders preserved.')
