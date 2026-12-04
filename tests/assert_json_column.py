import json
import sys

destination, value = sys.argv[1], sys.argv[2]
if value in ("", "NULL", "\\N"):
    sys.exit(f"FAIL: {destination}: json column came back empty")

try:
    parsed = json.loads(value)
except json.JSONDecodeError as error:
    sys.exit(f"FAIL: {destination}: json column is not valid JSON: {error}: {value[:120]}")

if not isinstance(parsed, (dict, list)):
    sys.exit(f"FAIL: {destination}: json column parsed to {type(parsed).__name__}, not an object or array")

print(f"  json column round-tripped as {type(parsed).__name__}")
