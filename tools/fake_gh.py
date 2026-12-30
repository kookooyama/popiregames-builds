"""Stands in for the `gh` calls publish.ps1 makes, keeping the releases in the folder $FAKE_GH.

`fake_gh.py list` prints what the launcher's list would say about them.
"""

import json
import os
import shutil
import sys
from pathlib import Path

root = Path(os.environ["FAKE_GH"])
releases = [json.loads(file.read_text("utf-8")) for file in sorted(root.glob("*.json"))]
args = sys.argv[1:]

if args[0] == "list":
    sys.path.insert(0, str(Path(__file__).parent.parent / ".github"))
    from update_list import build_list

    games, problems = build_list(releases, [], shutil.copy)
    print(json.dumps({"games": games, "problems": problems}))
elif args[0] == "api":
    if not any(args[1].endswith(f"/releases/tags/{release['tag_name']}") for release in releases):
        sys.exit("gh: Not Found (HTTP 404)")
    print("{}")
elif args[:2] == ["release", "create"]:
    tag, files, options = args[2], args[3:args.index("--repo")], args[args.index("--repo"):]
    options = dict(zip(options[::2], options[1::2]))
    folder = root / tag
    folder.mkdir()
    assets = []
    for file in files:
        kept = shutil.copy(file, folder)
        assets.append({"id": str(kept), "name": Path(file).name, "size": Path(file).stat().st_size,
                       "browser_download_url": str(kept)})
    release = {"tag_name": tag, "name": options["--title"], "draft": False, "assets": assets,
               "body": Path(options["--notes-file"]).read_text("utf-8-sig"),
               "published_at": f"2026-01-01T00:00:{len(releases):02}Z"}
    (root / f"{len(releases):02}.json").write_text(json.dumps(release), "utf-8")
else:
    sys.exit(f"gh: unexpected {args}")
