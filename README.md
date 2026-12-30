# Popire Games builds

Test builds for the Popire Games launcher.

## Publish from your PC

Once per PC: clone this repository, install [GitHub's command line tool](https://cli.github.com) and sign in.

```powershell
winget install GitHub.cli
gh auth login
```

Once per game: copy `template.cmd` and give the copy the game's name, such as `Space Racer.cmd`.

For every new build, export the game into a new version folder and double-click the game's `.cmd`:

```
popiregames-builds
  template.cmd
  Space Racer.cmd
  Builds
    Space Racer
      0.0.1           the exported game
      0.0.2
      0.0.2.txt       optional: what's new in that version
      cover.png       optional, or cover.jpg; ideally 1600x900
```

It publishes the newest version, unless that is online already. The launcher shows it a few minutes later.

- The `.cmd` file's name is the name in the launcher. Renaming it makes a new game.
- Version numbers need at least one dot. `0.0.10` is newer than `0.0.9`.
- `Builds` stays on your PC. Only the zipped games are uploaded.
- To keep a game's versions somewhere else, change `VERSIONS` in its `.cmd`. If you commit that file, everyone can
  see the path.
- `publish.cmd` publishes every game in `Builds` at once.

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
