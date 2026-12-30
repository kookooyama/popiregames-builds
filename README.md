# Popire Games builds

Test builds for the Popire Games launcher.

## Add a game or a new version

1. [Draft a new release](https://github.com/kookooyama/popiregames-builds/releases/new).
2. **Tag:** type a new one with the game and version, such as `hill-runner-0.0.1`, and choose **Create new tag**.
3. **Title:** the game's name and version, such as `Hill Runner 0.0.1`.
4. **Description** (optional): what's new. The launcher shows it.
5. Drag in the zipped game. For a cover, also drag in a `.png` or `.jpg`, ideally 1600x900. Later versions keep it.
6. **Publish release.**

The launcher shows it a few minutes later. It always offers the highest version, and `0.0.10` counts as higher
than `0.0.9`. Deleting a release takes that version out of the launcher.

- A zip can be up to 2 GB.
- If the zip has several programs in it, give the one that starts the game the same name as the game.
- If something is wrong with a release, GitHub emails you and the reason is under **Actions**. The launcher keeps
  offering the version before it.
- Anyone can download what is here, and code and art can be extracted from it. Never put passwords or keys in a game.

`catalog.json` is written automatically. Don't edit it by hand.
