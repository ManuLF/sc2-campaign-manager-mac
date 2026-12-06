# SC2 Campaign Manager for Mac (unofficial)

A native macOS port of the StarCraft II Custom Campaign Manager
([SC2CCM](https://github.com/7thace/SC2CCM) by 7thAce and GiantGrantGames). It installs community-made
campaigns into StarCraft II on a Mac, and takes them out again.

**Not the official CCM and not affiliated with Blizzard Entertainment.** See [LICENSE](LICENSE).

> **Beta.** It works with Wings of Liberty campaigns on a Mac. Heart of the Swarm, Legacy of the Void and Nova Covert Ops
> follow the same logic but have not been played in game yet ([test table](docs/TESTING.md)). Back up anything you care about,
> and please [report problems](../../issues).

## Quick start

1. Install: download the DMG from Releases, drag the app to Applications, and allow it once in
   System Settings (the app is not notarized, [here is how](docs/INSTALL.md#first-launch-apple-could-not-verify)).
2. Drag a campaign `.zip` (or folder) onto the window, or click **Import**.
3. Select it in its campaign's panel and click **Activate**.
4. In StarCraft II: **Campaign → the campaign it replaces (e.g. Wings of Liberty) → New Campaign**.
   There is no separate menu for custom campaigns.

Only switch campaigns from the game's main menu, never during a mission.

## What the buttons do

| Button | Effect |
|---|---|
| **Activate** / **Reinstall** | Copies the selected campaign into the game, replacing the original missions. |
| **Deactivate** | Removes the installed copy and brings back Blizzard's campaign. The custom campaign stays in your library. |
| **Delete** | Moves the campaign to the Trash, with the dependency files (in `Mods`) that no other campaign uses. |
| **Import** | Adds a `.zip` or folder to your library. Importing a newer version of a campaign replaces the old one. |
| **Launch StarCraft II** | Starts the game. |

Your original saves are never touched. Start a new campaign for the custom one; the old saves are there again
after you deactivate it.

## Questions

- **Where do I find campaigns?** The original CCM's community shares them on its [Discord server](https://discord.gg/UCDyZyr6gg) (channel `#getting-started`),
  and campaign makers also post on their own pages. A campaign needs a `metadata.txt` ([format](docs/CAMPAIGN-AUTHORS.md)).
  This port is not run by that community; ask your questions about the Mac app here on GitHub.
- **My campaign vanished after a game update.** Updates and Battle.net "Scan and Repair" can remove the installed
  files. The app shows a **Reinstall** banner.
- **Does it work with Heart of the Swarm, Legacy of the Void and Nova Covert Ops?** The code follows the Windows
  version for all four, but only Wings of Liberty has been played on a Mac so far. See [docs/TESTING.md](docs/TESTING.md).
- **Something broke.** See the [troubleshooting table](docs/INSTALL.md#troubleshooting), and use **Copy** in the
  console to attach the log to a bug report.

## How it works

Same as the Windows version, so the same zips work:

- Game folder: `/Applications/StarCraft II` by default (change it with **Change…**).
- Imports are unpacked to `Maps/CustomCampaigns/<name>`. `*.SC2Mod` dependencies move to `Mods/`;
  `lotvprologue` folders go to `Maps/Campaign/voidprologue`.
- Activating copies the folder that holds `metadata.txt` into `Maps/Campaign` (Wings of Liberty),
  `Maps/Campaign/swarm` (Heart of the Swarm), `Maps/Campaign/void` (Legacy of the Void) or
  `Maps/Campaign/nova` (Nova Covert Ops).

Differences from the Windows version: dropped folders are copied (not moved), deleted campaigns go to the
Trash, unsafe zips (paths escaping their folder) are refused, updates replace old copies, dependencies are
tracked, and the app does not update itself (it only tells you a new release exists).

Campaigns imported with version 1.0.0 have no dependency list. Until you import them again, **Delete** keeps
shared dependencies in `Mods` rather than risk breaking them.

## Security

A campaign is trusted code for the game, but a zip should never be able to touch anything outside the game folder.
See [docs/SECURITY.md](docs/SECURITY.md) for what is protected and how to report a problem.

## Build and test

Needs only the Xcode Command Line Tools (`xcode-select --install`).

```bash
./test.sh      # file-logic tests against a temporary fake game folder
./build.sh     # builds a universal (Apple silicon + Intel) app into build/
./release.sh   # tests, builds and packages build/SC2-Campaign-Manager-<version>.dmg
```

The app icon is drawn in code by `tools/make-icon.swift` during the build (no image files, no game artwork).

### Publishing a release (free)

1. Update `VERSION` and `CHANGELOG.md`, commit, then `git tag v<version> && git push --tags`.
2. The GitHub Action in `.github/workflows/release.yml` runs the tests, builds the DMG on a free macOS runner and
   attaches it to a GitHub Release. The app then checks that repository for updates.
3. To make a local build check for updates too: `GITHUB_REPO=<owner>/<repo> ./build.sh`.

## Credits and licence

Original CCM by **7thAce and GiantGrantGames** (MIT). Thanks also to **MajorKaza**, listed as a contributor to the original project,
and to the CCM community on [Discord](https://discord.gg/UCDyZyr6gg) that makes the campaigns this app installs. Mac port: see [LICENSE](LICENSE), which keeps the original notice.
StarCraft is a trademark of Blizzard Entertainment. No Blizzard artwork is used; the interface and icon are drawn in code.
