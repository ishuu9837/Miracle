"""Generate the in-app reference from the provided Markdown and the reviewed ID mapping."""
import csv,json,re,sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
entries=re.split(r'^### ',Path(sys.argv[1]).read_text(),flags=re.M)[1:]
mapping=list(csv.DictReader((root/'Docs/ReportMapping.csv').open()))
assert len(entries)==len(mapping)==549
profiles=[]
for block,row in zip(entries,mapping):
    position,name=block.splitlines()[0].split('. ',1)
    assert position==row['Report position'] and name==row['Reference name']
    options=re.findall(r'^  - (.+)$',block,re.M)
    purpose=re.search(r'^- Purpose: (.+)$',block,re.M)
    profiles.append(dict(id=int(position),tool=int(row['Miracle ID']),title=name,
        purpose=purpose[1] if purpose else '',listing='detail: listing' in block,options=options))
assert len(set(p['tool'] for p in profiles))==542
assert sum(len(p['options']) for p in profiles)==2587
(root/'Resources/OptionProfiles.json').write_text(json.dumps(profiles,ensure_ascii=False,indent=1)+'\n')
print(len(profiles),sum(p['listing'] for p in profiles),sum(not p['options'] for p in profiles))
