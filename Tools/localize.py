"""Compile prepared translations only. Run python3 Tools/localize.py after editing Localization."""
import json
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
# The native apps share the union of Apple system languages and regional
# App Store localizations. Keep an explicit list so deleting a file fails CI.
locales = """
ar bg bn ca cs da de el en en-AU en-CA en-GB en-IN es es-419 es-MX es-US
fi fr fr-CA gu he hi hr hu id it ja kk kn ko lt ml mr ms nb nl or pa
pl pt-BR pt-PT ro ru sk sl sv ta te th tr uk ur vi zh-Hans zh-Hant zh-Hant-HK
""".split()
source = root / 'Localization'

feedback = dict(line.split('\t') for line in (source / 'Feedback.tsv').read_text().splitlines())
if set(feedback) != set(locales):
    sys.exit('Missing or unexpected feedback translations')

def read(locale):
    rows = []
    for folder in [source, source / 'Media']:
        path = folder / (locale + '.txt')
        if not path.is_file():
            sys.exit(f'Missing prepared translation: {path}')
        rows.extend(line.split('|') for line in path.read_text(encoding='utf8').splitlines())
    return rows + [feedback[locale].split("|")]

english = read('en')
keys = sum(english, [])
if len(keys) != len(set(keys)):
    sys.exit('Duplicate source key')
purpose = 'Use the photos and files you choose as countdown backgrounds.'
if english[-2][-1] != purpose:
    sys.exit('Missing media permission text')
translations = {}
for folder in [source, source / 'Media']:
    unexpected = {p.stem for p in folder.glob('*.txt')} - set(locales)
    if unexpected:
        sys.exit(f'Unregistered locales in {folder}: {sorted(unexpected)}')
for locale in locales:
    rows = read(locale)
    if list(map(len, rows)) != list(map(len, english)):
        sys.exit(f'{locale}: missing or extra fields')
    translations[locale] = dict(zip(keys, sum(rows, [])))
    for i, row in enumerate(rows):
        for k, v in zip(english[i], row):
            # All strings are literals. Quantities and plurals are formatted
            # by Foundation, so no translation may introduce format tokens.
            limit = 220 if i in (4, 5) else 180 if i >= 12 else 48
            if not v.strip() or v.strip() != v or '%' in v or '\\(' in v or len(v) > limit:
                sys.exit(f'{locale}: invalid or oversized field {k}: {v}')
    if not locale.startswith('en') and (rows[0][0] == keys[0] or rows[-2][-1] == purpose):
        sys.exit(f'{locale}: untranslated display name or media purpose')
    for key in ['Kids Countdown', 'Timers']:
        if len(translations[locale][key]) > 15:
            sys.exit(f'{locale}: short bundle name exceeds 15 characters: {key}')

# Also check SwiftUI literals. These are localized by SwiftUI even when
# the source does not need a call to tr(). Numeric punctuation isn't copy.
literal = re.compile(
    r'\b(?:String\(localized: |(?:tr|Text|Section|GroupBox|Link|Button|Label|DatePicker|Picker|Toggle|alert|Menu|'
    r'Window|WindowGroup|CommandMenu|LabeledContent|confirmationDialog|accessibilityValue|'
    r'navigationTitle|accessibilityLabel|accessibilityHint|help|TextField|Stepper|ContentUnavailableView)'
    r'\()"([^"\\\n]+)"'
)
for folder in ['Sources', 'Mobile', 'Mac/Sources', 'Shelf']:
    for path in (root / folder).glob('*.swift'):
        for key in literal.findall(path.read_text()):
            if any(c.isalpha() for c in key) and key not in keys:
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
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(contents, encoding='utf8')

def names(title, short):
    return {'CFBundleDisplayName': title, 'CFBundleName': short}

app = names(keys[0], 'Kids Countdown')
catalog('Sources', 'Localizable', {k:k for k in keys if k not in [purpose, 'Kids Countdown']})
catalog('Sources', 'InfoPlist', app)
catalog('Shelf', 'Localizable', {keys[1]:keys[1]})
catalog('Shelf', 'InfoPlist', names(keys[1], 'Timers'))
media = {**app, 'NSPhotoLibraryUsageDescription': purpose}
catalog('Mobile', 'InfoPlist', media)
folders = ['DesktopFolder', 'DocumentsFolder', 'DownloadsFolder', 'RemovableVolumes', 'NetworkVolumes']
catalog('Mac/Resources', 'InfoPlist', {**media, **{f'NS{item}UsageDescription': purpose for item in folders}})
print(f'{len(locales)} locales, {len(keys)} strings, tvOS, Top Shelf, mobile and Mac')
