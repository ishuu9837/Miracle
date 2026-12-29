"""Combine catalog, input, interactive and live XCTest logs into a per-tool report."""
import csv
import json
import re
import sys
from pathlib import Path

catalog = json.loads((Path(__file__).resolve().parents[1] / "Resources/ToolCatalog.json").read_text())
if len(sys.argv) < 2:
    raise SystemExit("Pass the catalog, workflow and capture test logs as arguments.")
text = "\n".join(Path(p).read_text(errors="replace") for p in sys.argv[1:])
def matches(pattern):
    return re.findall("^" + pattern + "$", text, re.M)

def require(value, message):
    if not value:
        raise SystemExit(message)

def passed(name):
    require(re.search(r" " + name + r"\]' passed", text), "Missing successful test " + name)

for name in ["testCatalogProbe", "testDockPersistenceAndInputCoverage", "testAuditImageRecipes",
             "testEngines", "testTimersAndKeyboard", "testCreativeWorkflows", "testCameraPreview", "testLiveCapture"]:
    passed(name)
ids = {str(t["id"]) for t in catalog}
probes = matches(r"PROBE (\d+) (OUTPUT|REVIEW) (.+)")
inputs = dict(matches(r"INPUTBAR (\d+) (.+)"))
require(len(probes) == len(ids) == len(catalog) == 608, "Expected 608 unique probes")
require({p[0] for p in probes} == ids == set(inputs), "Incomplete probe or input coverage")
evidence = {i: result for i, status, result in probes if status == "OUTPUT"}
for i in matches(r"IMAGE SAMPLE (\d+)"):
    evidence[i] = "Image recipe rendered and decoded"
for i in matches(r"DESK (\d+)"):
    evidence[i] = "Mounted workflow check in RemainingTests"
for i, result in matches(r"LIVE (\d+) (.+)"):
    evidence[i] = "Live capture " + result
evidence["118"] = "TeX engines compiled sample PDF with text readback"
require(set(evidence) == ids, "Missing or unknown IDs " + str(ids ^ set(evidence)))
writer = csv.writer(sys.stdout,lineterminator="\n")
writer.writerow(["ID","Category","Tool","Accepted input","Evidence (sample coverage only)"])
for t in sorted(catalog,key=lambda t:t["id"]):
    i = str(t["id"])
    writer.writerow([i,t["category"],t["title"],inputs[i],evidence[i]])
