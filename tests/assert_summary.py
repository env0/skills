import json
import sys

path = sys.argv[1]
rows = [json.loads(line) for line in open(path) if line.strip()]
if not rows:
    sys.exit(f"FAIL: {path} is empty")

failed = False
for row in rows:
    errors = row.get("source_errors", 0) + row.get("destination_errors", 0)
    if errors or row.get("state_error"):
        failed = True
        print(f"FAIL: {row.get('source_name')} -> {row.get('destination_name')}: {row}")
    else:
        print(f"  summary {row.get('source_name')}: {row.get('resources', 0)} resources, 0 errors")

sys.exit(1 if failed else 0)
