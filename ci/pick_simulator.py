"""Select an available iOS simulator from simctl list devices available -j."""
import json
import sys


family = "iPad" if "--ipad" in sys.argv else "iPhone"
preferred = "13-inch" if family == "iPad" else "Pro Max"
prefer_large = family == "iPad" or "--promax" in sys.argv
choices = []
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if "iOS-" not in runtime:
        continue
    version = tuple(int(x) for x in runtime.split("iOS-")[-1].split("-") if x.isdigit())
    if version < (17,):
        continue
    for device in devices:
        if device.get("isAvailable") and device["name"].startswith(family):
            if '--small' in sys.argv and 'iPhone SE' not in device['name']:
                continue
            large = prefer_large and preferred in device["name"]
            choices.append((large, version, device["name"], device["udid"]))
if not choices:
    sys.exit(f"No available {family} simulator")
_, _, name, udid = max(choices)
print(name, file=sys.stderr)
print(udid)
