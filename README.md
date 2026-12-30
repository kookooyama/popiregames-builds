# Popire Games builds

Test builds of our games.

**[Download the launcher](https://github.com/kookooyama/popiregames-builds/releases/download/launcher/PopireGames.exe)**
and double-click it to install and play them. Windows may warn about an unknown publisher: choose **More info**,
then **Run anyway**.

## Publish from your PC

Once per PC: clone this repository, install [GitHub's command line tool](https://cli.github.com) and sign in.

```powershell
winget install GitHub.cli
gh auth login
```

For every new build, export the game into a new version folder and double-click `publish.cmd`:

```
popiregames-builds
  publish.cmd
  Builds
    Space Racer
      0.0.1           the exported game
      0.0.2
      0.0.2.txt       optional: what's new in that version
      cover.png       optional, or cover.jpg; ideally 1600x900
    My Other Game
      0.0.1
```

It goes through all the games, publishes the newest version of each one that isn't online yet, and leaves the rest
alone. The launcher shows it a few minutes later. If there is a newer build of the launcher itself, that goes to the
download link above.

- The folder's name is the name in the launcher. Renaming it makes a new game.
- Version numbers need at least one dot. `0.0.10` is newer than `0.0.9`.
- `Builds` stays on your PC. Only the zipped games are uploaded.

To publish a single game, copy `template.cmd` and give the copy the game's name, such as `Space Racer.cmd`. If you
keep that game's versions outside `Builds`, change `VERSIONS` in the copy. Anyone can see that path if you commit it.

## Publish on the website

[Draft a new release](https://github.com/kookooyama/popiregames-builds/releases/new), and:

1. **Tag:** type a new one that no other release has, such as `space-racer-0.0.1`, and create it.
2. **Title:** the game's name and version, such as `Space Racer 0.0.1`. The launcher takes both from here.
3. **Description** (optional): what's new.
4. Drag in the zipped game and, if you like, a `.png` or `.jpg` cover.
5. **Publish release.**

## Good to know

- The launcher offers the highest version. Deleting a release takes that version out of the launcher.
- A zip can be up to 2 GB.
- If the zip has several programs in it, give the one that starts the game the same name as the game.
- If something is wrong with a release, GitHub emails you and the reason is under **Actions**. The launcher keeps
  offering the version before it.
- Anyone can download what is here, and code and art can be extracted from it. Never put passwords or keys in a game.

`catalog.json` is written automatically. Don't edit it by hand.
