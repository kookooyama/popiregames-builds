"""Stands in for the `gh` calls publish.ps1 makes, keeping the releases in the folder $FAKE_GH.

The private repository's are in $FAKE_GH/private, which is missing until a test makes it. A file called public in it
makes that repository public. The launcher's newest build is the number in $FAKE_GH/build.txt.

`fake_gh.py list` prints what the launcher's list would say about them, and `fake_gh.py list popiregames-private` about
the private ones.
"""

import hashlib
import json
import os
import shutil
import sys
import zipfile
from pathlib import Path

root = Path(os.environ["FAKE_GH"])
private = "popiregames-private" in " ".join(sys.argv)
if private:
    root /= "private"
    if not root.exists():
        sys.exit("gh: Not Found (HTTP 404)")
releases = [json.loads(file.read_text("utf-8")) for file in sorted(root.glob("*.json"))]
args = sys.argv[1:]

if args[0] == "list":
    sys.path.insert(0, str(Path(__file__).parent.parent / ".github"))
    from update_list import build_list, find_launcher

    games, problems = build_list(releases, [], shutil.copy)
    print(json.dumps({"games": games, "problems": problems, "launcher": find_launcher(releases)}))
elif args[0] == "api" and "/actions/" in " ".join(args):
    assert "branch=trunk" in args and "status=success" in args
    build = root / "build.txt"
    runs = [{"id": 1000 + int(build.read_text()), "run_number": int(build.read_text())}] if build.exists() else []
    print(json.dumps({"workflow_runs": runs}))
elif args[0] == "api" and args[1].count("/") == 2:
    print(json.dumps({"default_branch": "trunk", "private": private and not (root / "public").exists()}))
elif args[0] == "api":
    found = [release for release in releases if args[1].endswith(f"/releases/tags/{release['tag_name']}")]
    if not found:
        sys.exit("gh: Not Found (HTTP 404)")
    print(json.dumps(found[0]))
elif args[:2] == ["run", "download"]:
    Path(args[args.index("--dir") + 1], "PopireGames.exe").write_text(f"launcher from run {args[2]}")
elif args[0] == "release":
    tag, files, options = args[2], args[3:args.index("--repo")], args[args.index("--repo"):]
    options = {option: value for option, value in zip(options, options[1:] + [None]) if option.startswith("--")}
    known = [index for index, release in enumerate(releases) if release["tag_name"] == tag]
    if (args[1] == "create") == bool(known):
        sys.exit(f"gh: cannot {args[1]} {tag}")
    number = known[0] if known else len(releases)
    release = releases[number] if known else {
        "tag_name": tag, "draft": False, "assets": [], "published_at": f"2026-01-01T00:00:{number:02}Z"}

    folder = root / tag
    folder.mkdir(exist_ok=True)
    for file in files:
        if file.endswith(".zip") and any("\\" in name for name in zipfile.ZipFile(file).namelist()):
            sys.exit("gh: the zip has backslashes in its file names")
        kept = str(shutil.copy(file, folder))
        release["assets"] = [asset for asset in release["assets"] if asset["id"] != kept]
        release["assets"].append({"id": kept, "name": Path(file).name, "size": Path(file).stat().st_size,
                                  "digest": "sha256:" + hashlib.sha256(Path(file).read_bytes()).hexdigest(),
                                  "browser_download_url": kept})
    if "--title" in options:
        release |= {"name": options["--title"], "latest": "--latest" in options,
                    "body": Path(options["--notes-file"]).read_text("utf-8-sig")}
    (root / f"{number:02}.json").write_text(json.dumps(release), "utf-8")
else:
    sys.exit(f"gh: unexpected {args}")
