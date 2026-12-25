"""Fail when runtime Chinese text lacks English or a printf placeholder changes."""
import json,re
from catalog import ROOT,strings
catalog=json.loads((ROOT/'assets/i18n/en.json').read_text())
missing=[source for source in strings() if source not in catalog]
assert not missing, f'Missing English: {missing}'
for source,english in catalog.items():
    assert english.strip(), f'Empty translation: {source}'
    assert not re.search(r'[\u3400-\u9fff]',english), f'Untranslated English: {source}'
    assert re.findall(r'%(?:0[0-9]+)?[dsf]',source)==re.findall(r'%(?:0[0-9]+)?[dsf]',english), f'Placeholder mismatch: {source}'
print(f'PASS: {len(catalog)} English entries, runtime coverage and placeholders')
