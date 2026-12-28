"""Usage: python3 Scripts/catalog-report.py <combined OptionsTests and TeXTests log>."""
import csv, re, sys
from collections import Counter
from pathlib import Path

base = Path(__file__).resolve().parents[1]
log = Path(sys.argv[1]).read_text()
if 'OPTIONS SURFACES 608' not in log or "testEngines]' passed" not in log or not re.search(r'Executed \d+ tests?, with 0 failures',log) or ' failed (' in log:
    sys.exit('Need complete passing OptionsTests and TeXTests')
rows = list(csv.DictReader((base/'Docs/ToolStatus.csv').open()))
inputs = dict(re.findall(r'INPUTBAR (\d+) ([^\n]+)',log))
checks = {key:(status,detail) for key,status,detail in re.findall(r'PROBE (\d+) (OUTPUT|REVIEW) ([^\n]+)',log)}
images = set(re.findall(r'IMAGE SAMPLE (\d+)',log))
if len(checks)!=608 or len(inputs)!=608 or len(images)!=46:
    sys.exit(f'Incomplete evidence: {len(checks)} tools, {len(inputs)} inputs, {len(images)} recipes')
desks = {
    "42":"Two images displayed side by side, sampled both colours",
    "58":"Loaded image and checked displayed pixels",
    "134":"Single-page PDF presentation, navigated both pages",
    "145":"Continuous PDF view, navigated both pages",
    "212":"Red and green selections produced different renders",
    "333":"Markdown entered, rendered and saved with exact readback",
    "336":"Markdown entered, checked preview change and emphasis parsing",
    "378":"SVG loaded and rendered with original aspect ratio",
    "253":"Synthetic A key ignored before activation and displayed after activation"
}
for key in ("405","426","432","455"):
    desks[key]="Observed timer advancing, pause, resume and reset"
verified={}
for filename in sys.argv[2:]:
    extra=Path(filename).read_text()
    if " failed (" in extra or not re.search(r"Executed \d+ tests?, with 0 failures",extra):
        sys.exit("Expected passing supplemental test log: "+filename)
    for key in re.findall(r"^DESK (\d+)$",extra,re.M):
        case="testTimersAndKeyboard" if key in ("405","426","432","455","253") else "testCreativeWorkflows"
        if case+"]' passed" in extra:
            verified[key]=("Hosted workflow",desks[key])
    if "testLiveCapture]' passed" in extra:
        for key,detail in re.findall(r"^LIVE (\d+) (.+)$",extra,re.M):
            verified[key]=("Live capture",detail)
counts = Counter()
with (base/'Docs/PitchAudit.csv').open('w',newline='') as f:
    writer=csv.writer(f)
    writer.writerow(['ID','Tool','Category','Accepted input','Check level','Observed','Manual 2.1'])
    for row in rows:
        key=row['ID']
        result,detail=checks[key]
        if key in images:
            result,detail='OUTPUT','Rendered and decoded image'
        if key=='118':
            result,detail='OUTPUT','TeX engines compiled sample and PDF text matched'
        if result=='REVIEW':
            level='Live test required' if key in ['98','253','543','551','553','640'] else 'Review required'
        elif 'only' in detail or 'parser' in detail or 'decode' in detail and key=='378':
            level='Component only'
        else:
            level='Sample output'
        if key in verified:
            level,detail=verified[key]
        counts[level]+=1
        writer.writerow([key,row['Tool'],row['Category'],inputs[key],level,detail,row['Manual 2.1']])
print(counts)
