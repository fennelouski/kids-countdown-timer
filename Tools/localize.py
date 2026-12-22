"""Compile prepared translations only. Run python3 Tools/localize.py after editing Localization."""
import json
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
# tvOS 26.4 TVSettings languages, with modern language/script tags.
locales = """ar ca cs da de el en en-AU en-GB es es-419 es-US fi fr fr-CA he hi hr hu id it ja ko ms nl nb pl pt-BR pt-PT ro ru sk sl sv th tr uk vi zh-Hans zh-Hant-HK zh-Hant""".split()
source = root / 'Localization'

def read(locale):
    return [line.split('|') for line in (source / (locale + '.txt')).read_text(encoding='utf8').splitlines()]

english = read('en')
keys = sum(english, [])
if len(keys) != len(set(keys)):
    sys.exit('Duplicate source key')
translations = {}
for locale in locales:
    rows = read(locale)
    if list(map(len, rows)) != list(map(len, english)):
        sys.exit(f'{locale}: missing or extra fields')
    translations[locale] = dict(zip(keys, sum(rows, [])))
    for i, row in enumerate(rows):
        for k, v in zip(english[i], row):
            if not v.strip() or v.strip() != v or '%' in v or '\\(' in v or len(v) > (220 if i in (4,5) else 48):
                sys.exit(f'{locale}: invalid or oversized field {k}: {v}')
for path in (root/'Sources').glob('*.swift'):
    for key in re.findall(r'\btr\("([^"]+)"\)', path.read_text()):
        if key not in keys:
            sys.exit(f'{path}: missing translation for {key}')

def catalog(folder, name, entries):
    path = root / folder / (name + '.xcstrings')
    strings = {}
    for key, original in entries.items():
        values = {lang: {'stringUnit': {'state': 'translated', 'value': table[original]}}
                  for lang, table in translations.items()}
        strings[key] = {'extractionState': 'manual', 'localizations': values}
    contents = json.dumps({'sourceLanguage':'en', 'strings':strings, 'version':'1.0'}, ensure_ascii=False, indent=2) + '\n'
    if '--check' in sys.argv:
        if not path.exists() or path.read_text() != contents:
            sys.exit(f'{path} is stale. Run python3 Tools/localize.py')
    else:
        path.write_text(contents, encoding='utf8')

for folder, title in [('Sources', keys[0]), ('Shelf', keys[1])]:
    catalog(folder, 'InfoPlist', {'CFBundleDisplayName':title})
    catalog(folder, 'Localizable', {k:k for k in (keys if folder == 'Sources' else [title])})
print(f'{len(locales)} locales, {len(keys)} strings, app and Top Shelf')
