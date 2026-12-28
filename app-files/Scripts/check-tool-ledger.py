"""Validate catalog coverage and block packaging when a failure is recorded."""
import csv
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
def resource(name):
    return json.loads((root / 'Resources' / name).read_text())

tools = resource('ToolCatalog.json')
profiles = resource('OptionProfiles.json')
with (root / 'Docs/ToolStatus.csv').open(newline='') as stream:
    rows = list(csv.DictReader(stream))
catalog = {tool['id']:tool['title'] for tool in tools}
if not (len(catalog)==len(tools)==len(profiles)==len(rows)==608):
    raise SystemExit('Unexpected catalog, profile or ledger count')
if {p['tool']:p['title'] for p in profiles} != catalog:
    raise SystemExit('Missing, duplicate or mismatched tool profiles')
if {int(r['ID']):r['Tool'] for r in rows} != catalog:
    raise SystemExit('Refresh the tool ledger for this catalog')
for row in rows:
    for key in ('Workspace layout','Engine sample','Manual 2.0','Manual 2.1'):
        if row[key] not in ('PASS','NOT TESTED'):
            raise SystemExit(f"Blocked by tool {row['ID']} ({key}): {row[key]}")
    if row['Engine sample']=='PASS' and not row['Evidence']:
        raise SystemExit('Missing engine sample evidence for '+row['ID'])
for key in ('Workspace layout','Engine sample','Manual 2.0','Manual 2.1'):
    print(key, sum(row[key]=='PASS' for row in rows), 'of',len(rows))
