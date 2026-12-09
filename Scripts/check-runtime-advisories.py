"""Check OSV's Git ranges for the pinned native source commits."""
import json
from pathlib import Path
import sys
import urllib.request

pins = [line.split("\t") for line in Path(__file__).with_name("runtime-commits.tsv").read_text().splitlines()]
query = {"queries": [{"commit": commit} for _, commit in pins]}
request = urllib.request.Request(
    "https://api.osv.dev/v1/querybatch",
    data=json.dumps(query).encode(),
    headers={"Content-Type": "application/json"},
)
with urllib.request.urlopen(request, timeout=30) as response:
    results = json.load(response)["results"]

if len(results) != len(pins) or any(row.get("nextPageToken") for row in results):
    sys.exit("OSV returned an incomplete report.")

has_findings = False
for (name, commit), result in zip(pins, results):
    advisories = [item["id"] for item in result.get("vulns", [])]
    print(f"{name} {commit[:12]}: {', '.join(advisories) or 'no Git-range matches'}")
    has_findings |= bool(advisories)
sys.exit(has_findings)
