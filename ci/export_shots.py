"""Recover KitLog's named screenshots from the passed xcresult attachments."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


PAGES = ("01-bench", "02-saved", "03-entry", "04-timeline", "05-compare", "06-share", "07-checklist", "08-techniques", "09-shelf", "10-stats", "11-backup", "12-reminder")
EXPECTED = {f"store-{lang}-{page}" for lang in ("zh-Hans", "en", "ja") for page in PAGES}


def export(result, output):
    with TemporaryDirectory() as directory:
        raw = Path(directory) / "attachments"
        subprocess.run(["xcrun", "xcresulttool", "export", "attachments",
                        "--path", result, "--output-path", str(raw)], check=True)
        shots = {}
        for group in json.loads((raw / "manifest.json").read_text(encoding="utf-8")):
            for item in group["attachments"]:
                label = item.get("suggestedHumanReadableName") or ""
                match = re.match(r"^(store-[a-zA-Z0-9-]+)(?=[_.]|$)", label)
                if not match or match[1] not in EXPECTED or item.get("isAssociatedWithFailure"):
                    continue
                name = item["exportedFileName"]
                source = raw / name
                if source.name != name or source.suffix.lower() != ".png":
                    continue
                if match[1] in shots:
                    raise SystemExit(f"Duplicate screenshot: {match[1]}")
                shots[match[1]] = source
        missing = EXPECTED - shots.keys()
        if missing:
            raise SystemExit("Missing screenshots: " + ", ".join(sorted(missing)))
        output.mkdir(parents=True, exist_ok=True)
        for label, source in shots.items():
            shutil.copy2(source, output / f"{label}.png")
        print(f"Exported {len(shots)} KitLog screenshots")


if __name__ == "__main__":
    export(sys.argv[1], Path(sys.argv[2]))
