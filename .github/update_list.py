"""Writes catalog.json, the Popire Games launcher's list of games, from a repository's releases.

The private repositories run it for their games. This one, which is public, only has a release with the launcher.

A release is one version of one game: it is called "Hill Runner 0.0.1" and has the zipped game attached.
The highest version of each game goes in the list. A picture attached to a release becomes the game's cover.
"""

import hashlib
import json
import os
import re
import sys
import tempfile
import unicodedata
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

LIST = Path("catalog.json")

# The release that holds the launcher itself, which isn't a game. tools/publish.ps1 keeps it up to date, and writes
# which build it is in the text.
LAUNCHER_TAG = "launcher"
LAUNCHER_FILE = "PopireGames.exe"
BUILD = re.compile(r"^Build ([0-9]{1,9})\s*$", re.MULTILINE)

# "Hill Runner 0.0.1" or "Hill Runner - v0.0.1".
TITLE = re.compile(r"(?P<name>.*?\w.*?)[\s_:-]+v?(?P<version>[0-9]{1,9}(\.[0-9]{1,9}){1,3})", re.IGNORECASE)

# Programs that engines put next to the game.
HELPER = re.compile(r"(UnityCrashHandler|CrashReport|vc_?redist|UEPrereq|unins).*|.*\.console\.exe", re.IGNORECASE)


class Problem(Exception):
    """Something about a release that its author has to fix."""


def make_id(name):
    plain = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]+", "-", plain).strip("-")


def identify(release):
    """Returns the game's name and the version. Only the title counts, because a guess could invent a new game."""
    if match := TITLE.fullmatch((release["name"] or "").strip()):
        return match["name"].strip(), match["version"]
    raise Problem('give it a title with the name and version, such as "Hill Runner 0.0.1"')


def order(version):
    """Compares by number, so 0.0.10 is newer than 0.0.9 and 1.0 is the same as 1.0.0."""
    numbers = [int(part) for part in version.split(".")]
    return numbers + [0] * (4 - len(numbers))


def find_exe(path, game_id):
    try:
        with zipfile.ZipFile(path) as archive:
            files = [item for item in archive.infolist() if not item.is_dir()]
    except zipfile.BadZipFile:
        raise Problem("the zip can't be opened, so zip the game again") from None
    if any(item.flag_bits & 1 for item in files):
        raise Problem("the zip has a password, which the launcher can't open")

    exes = [PurePosixPath(item.filename.replace("\\", "/")) for item in files]
    exes = [exe for exe in exes if exe.suffix.lower() == ".exe" and not HELPER.fullmatch(exe.name)]
    if not exes:
        raise Problem("there is no .exe in the zip")

    # The game itself is nearest the top; programs deeper down belong to the engine.
    top = min(len(exe.parts) for exe in exes)
    exes = [exe for exe in exes if len(exe.parts) == top]
    if len(exes) > 1:
        exes = [exe for exe in exes if make_id(exe.stem) == game_id]
    if len(exes) != 1:
        raise Problem("the zip has more than one .exe, so give the one that starts the game the game's name")
    return str(exes[0])


def describe(release, name, version, old, download):
    """Returns the release's entry in the list. `old` saves downloading a zip that was already checked."""
    zips = [asset for asset in release["assets"] if asset["name"].lower().endswith(".zip")]
    if len(zips) != 1:
        raise Problem("attach one .zip with the game" + (f", not {len(zips)}" if zips else ""))
    asset = zips[0]

    game_id = make_id(name)
    if not 0 < len(game_id) <= 64:
        raise Problem("the game's name needs a letter from a to z or a digit, and at most 64 characters")

    if old and old.get("asset") == asset["id"]:
        checked = {key: old[key] for key in ("sha256", "exe")}
    else:
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder, "game.zip")
            download(asset["browser_download_url"], path)
            with path.open("rb") as file:
                checked = {"sha256": hashlib.file_digest(file, "sha256").hexdigest()}
            checked["exe"] = find_exe(path, game_id)

    return {
        "id": game_id,
        "name": name,
        "version": version,
        "released": release["published_at"],
        "notes": (release["body"] or "").replace("\r\n", "\n").strip(),
        "cover": None,
        "url": asset["browser_download_url"],
        "size": asset["size"],
        **checked,
        "asset": asset["id"],
    }


def find_cover(release):
    for asset in release["assets"]:
        if asset["name"].lower().endswith((".png", ".jpg", ".jpeg")):
            return asset["browser_download_url"]
    return None


def build_list(releases, old_games, download):
    """Returns the games for the list, and a message for each release that has something wrong with it."""
    old = {game["id"]: game for game in old_games}
    problems, versions = [], {}
    for release in releases:
        if release["draft"] or release["tag_name"] == LAUNCHER_TAG:
            continue
        try:
            name, version = identify(release)
            versions.setdefault(make_id(name), []).append((order(version), release, name, version))
        except Problem as problem:
            problems.append(f"{release['name'] or release['tag_name']}: {problem}")

    games = []
    for game_id, found in versions.items():
        found.sort(key=lambda item: (item[0], item[1]["published_at"]), reverse=True)
        for _, release, name, version in found:
            try:
                game = describe(release, name, version, old.get(game_id), download)
            except Problem as problem:
                # Fall back to the version before it, so the game doesn't vanish from the launcher.
                problems.append(f"{name} {version}: {problem}")
                continue
            game["cover"] = next(filter(None, (find_cover(item[1]) for item in found)), None)
            games.append(game)
            break
    return sorted(games, key=lambda game: game["name"].casefold()), problems


def find_launcher(releases):
    """Returns the newest launcher, which older ones update themselves to, or None if there isn't one."""
    release = next((release for release in releases if release["tag_name"] == LAUNCHER_TAG and not release["draft"]), None)
    if not release:
        return None
    build = BUILD.search(release["body"] or "")
    asset = next((asset for asset in release["assets"] if asset["name"] == LAUNCHER_FILE), None)
    if not build or not asset or not (asset.get("digest") or "").startswith("sha256:"):
        raise Problem("run publish.cmd again, because it isn't complete")
    return {
        "build": int(build[1]),
        "url": asset["browser_download_url"],
        "size": asset["size"],
        "sha256": asset["digest"].removeprefix("sha256:"),
    }


def request(url, accept=None):
    wanted = urllib.request.Request(url, headers={"User-Agent": "popiregames-builds"})
    if accept:
        # Private files are redirected to a storage service, which must not get the token.
        wanted.add_unredirected_header("Authorization", f"Bearer {os.environ['GITHUB_TOKEN']}")
        wanted.add_header("Accept", accept)
    return urllib.request.urlopen(wanted, timeout=60)


def fetch_releases(api):
    with request(api, "application/vnd.github+json") as answer:
        private = json.load(answer)["private"]
    releases, page = [], 1
    while True:
        with request(f"{api}/releases?per_page=100&page={page}", "application/vnd.github+json") as answer:
            batch = json.load(answer)
        releases += batch
        if len(batch) < 100:
            break
        page += 1
    if private:
        # The normal links only work in a browser that is signed in. These work with a key.
        for release in releases:
            for asset in release["assets"]:
                asset["browser_download_url"] = asset["url"]
    return releases


def download(url, path):
    is_private = url.startswith(os.environ["GITHUB_API_URL"])
    with request(url, "application/octet-stream" if is_private else None) as answer, path.open("wb") as file:
        while block := answer.read(1 << 20):
            file.write(block)


def main():
    old_games = json.loads(LIST.read_text("utf-8"))["games"]
    releases = fetch_releases(f"{os.environ['GITHUB_API_URL']}/repos/{os.environ['GITHUB_REPOSITORY']}")
    games, problems = build_list(releases, old_games, download)
    launcher = None
    try:
        launcher = find_launcher(releases)
    except Problem as problem:
        problems.append(f"The launcher: {problem}")
    content = {"schema": 1, "launcher": launcher, "games": games}
    LIST.write_text(json.dumps(content, indent=2, ensure_ascii=False) + "\n", "utf-8")

    if launcher:
        print(f"Launcher: build {launcher['build']}")
    for game in games:
        print(f"In the launcher: {game['name']} {game['version']}")
    for problem in problems:
        print(f"::error title=A release needs fixing::{problem}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
