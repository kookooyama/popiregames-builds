"""Run with: python3 .github/test_update_list.py"""

import io
import unittest
import zipfile

from update_list import Problem, build_list, find_launcher


class Releases:
    """Pretend releases, newest first like GitHub's, with the zips they hold."""

    def __init__(self):
        self.all, self.files, self.downloads = [], {}, 0

    def add(self, title, *files, tag="tag", pictures=(), zips=1, raw=None, draft=False, notes=None):
        number = len(self.files) + 1
        buffer = io.BytesIO()
        with zipfile.ZipFile(buffer, "w") as archive:
            for name in files:
                archive.writestr(name, name)
        names = ["build.zip", "build2.zip"][:zips] + list(pictures)
        assets = []
        for name in names:
            url = f"https://example.test/{number}/{name}"
            self.files[url] = raw or buffer.getvalue()
            assets.append({"id": len(self.files), "name": name, "size": len(self.files[url]), "browser_download_url": url})
        self.all.insert(0, {
            "name": title, "tag_name": tag, "draft": draft, "body": notes, "assets": assets,
            "published_at": f"2026-01-01T00:00:{number:02}Z",
        })

    def download(self, url, path):
        self.downloads += 1
        path.write_bytes(self.files[url])

    def build(self, old=()):
        return build_list(self.all, old, self.download)


class UpdateListTest(unittest.TestCase):
    def setUp(self):
        self.releases = Releases()

    def only(self):
        games, problems = self.releases.build()
        self.assertEqual([], problems)
        self.assertEqual(1, len(games))
        return games[0]

    def problem(self):
        games, problems = self.releases.build()
        self.assertEqual([], games)
        self.assertEqual(1, len(problems))
        return problems[0]

    def test_describes_a_release(self):
        self.releases.add("Café Runner 0.0.1", "Runner.exe", "Runner.console.exe", "data/x.exe", notes=" One\r\nTwo ")
        game = self.only()
        self.assertEqual(("cafe-runner", "Café Runner", "0.0.1", "Runner.exe", "One\nTwo"),
                         tuple(game[key] for key in ("id", "name", "version", "exe", "notes")))
        self.assertEqual("https://example.test/1/build.zip", game["url"])
        self.assertEqual(64, len(game["sha256"]))

    def test_understands_different_ways_to_write_the_title(self):
        for title, expected in [
            ("Hill Runner v0.2", ("Hill Runner", "0.2")),
            ("Hill Runner - 0.2.1", ("Hill Runner", "0.2.1")),
            ("Hill Runner 2 1.0.0", ("Hill Runner 2", "1.0.0")),
            ("Hill Runner 2.0 0.0.1", ("Hill Runner 2.0", "0.0.1")),
        ]:
            with self.subTest(title=title):
                self.releases = Releases()
                self.releases.add(title, "a.exe")
                game = self.only()
                self.assertEqual(expected, (game["name"], game["version"]))

    def test_offers_the_highest_version_and_keeps_the_cover(self):
        self.releases.add("Boat 0.0.9", "a.exe", pictures=["cover.PNG"])
        self.releases.add("Boat 0.0.10", "a.exe")
        self.releases.add("Boat 0.0.2", "a.exe")
        self.releases.add("Boat 9.0", "a.exe", draft=True)
        game = self.only()
        self.assertEqual("0.0.10", game["version"])
        self.assertEqual("https://example.test/1/cover.PNG", game["cover"])

    def test_the_launcher_is_not_a_game(self):
        self.releases.add("Popire Games launcher", tag="launcher", zips=0)
        self.releases.add("Launcher 0.0.1", "a.exe", tag="launcher-0.0.1")
        self.assertEqual("0.0.1", self.only()["version"])

    def test_finds_the_launcher(self):
        text = "Installs 2 games.\r\n\r\nBuild 12\r\n"
        self.assertIsNone(find_launcher([]))
        self.releases.add("Popire Games launcher", tag="launcher", zips=0, pictures=["PopireGames.exe"], notes=text)
        release = self.releases.all[0]
        with self.assertRaises(Problem):
            find_launcher(self.releases.all)
        release["assets"][0]["digest"] = "sha256:" + "a" * 64
        self.assertEqual({"build": 12, "url": "https://example.test/1/PopireGames.exe", "sha256": "a" * 64,
                          "size": release["assets"][0]["size"]}, find_launcher(self.releases.all))
        for change in ({"body": "Rebuild 12"}, {"body": None}, {"assets": []}):
            with self.subTest(change=change), self.assertRaises(Problem):
                find_launcher([release | change])

    def test_a_broken_release_falls_back_to_the_version_before(self):
        self.releases.add("Boat 0.1", "a.exe")
        self.releases.add("Boat 0.2", "readme.txt")
        self.releases.add("Alone 0.1", "a.exe")
        games, problems = self.releases.build()
        self.assertEqual([("Alone", "0.1"), ("Boat", "0.1")], [(game["name"], game["version"]) for game in games])
        self.assertEqual(["Boat 0.2: there is no .exe in the zip"], problems)

    def test_explains_what_is_wrong(self):
        for expected, arguments in [
            ("give it a title", dict(title="Boat", tag="mygame2-0.0.2")),
            ("give it a title", dict(title=None, tag="boat-0.0.2")),
            ("give it a title", dict(title="Boat 2")),
            ("give it a title", dict(title="v0.0.1")),
            ("attach one .zip", dict(title="Boat 0.1", zips=0)),
            ("not 2", dict(title="Boat 0.1", zips=2)),
            ("can't be opened", dict(title="Boat 0.1", raw=b"not a zip")),
            ("needs a letter", dict(title="船 0.1")),
        ]:
            with self.subTest(expected=expected, **arguments):
                self.releases = Releases()
                self.releases.add(arguments.pop("title"), "a.exe", **arguments)
                self.assertIn(expected, self.problem())

    def test_picks_the_right_exe(self):
        for files, expected in [
            (["Boat/Boat.exe", "Boat/UnityCrashHandler64.exe"], "Boat/Boat.exe"),
            (["Boat\\Boat.exe", "Boat\\Engine\\x.exe"], "Boat/Boat.exe"),
            (["Editor.exe", "My Boat.exe"], "My Boat.exe"),
        ]:
            with self.subTest(files=files):
                self.releases = Releases()
                self.releases.add("My Boat 0.1", *files)
                self.assertEqual(expected, self.only()["exe"])
        self.releases = Releases()
        self.releases.add("My Boat 0.1", "a.exe", "b.exe")
        self.assertIn("more than one .exe", self.problem())

    def test_downloads_each_zip_only_once(self):
        self.releases.add("Boat 0.1", "a.exe")
        first, _ = self.releases.build()
        second, _ = self.releases.build(old=first)
        self.assertEqual(first, second)
        self.assertEqual(1, self.releases.downloads)


if __name__ == "__main__":
    unittest.main()
