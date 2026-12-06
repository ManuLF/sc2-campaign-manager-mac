# Security

## What you are trusting

- **A campaign's author.** StarCraft II runs a campaign's maps and scripts. That is true of every custom campaign,
  with this app or the Windows manager, so install campaigns from people you trust.
- **This app**, which runs with your user's rights and changes files in `/Applications/StarCraft II`.

## What the app does to protect you

A campaign zip or folder should never be able to affect anything outside the game folder. The tests in
`Tests/CoreTests.swift` ("Attacks…") try to break these rules:

- Zips with absolute paths or `..` are refused.
- Symbolic links are removed from zips and folders and never copied into the game.
- Dependency lists shipped inside a campaign are ignored; the app writes its own, and only accepts plain `*.SC2Mod` names.
- Archives over 4 GB unpacked or with more than 20,000 files are refused, even if they misreport their size.
- Campaigns are checked in a temporary folder before replacing the installed one, so a failed install changes nothing.
- Files you put in `Maps/Campaign` yourself go to the Trash, not into the void.
- Deleted campaigns go to the Trash.

## Network

The only request is the update check: one HTTPS request to GitHub's releases API for this repository, at most once a day,
carrying a generic app name. GitHub sees your IP address. Turn it off in **How it works** or in the app menu.
The app only opens pages on this repository's GitHub URL, and never downloads or installs anything by itself.

## Known limits

- The app is not notarized and not sandboxed (see [INSTALL.md](INSTALL.md) for why).
- Release builds come from GitHub Actions on a version tag; verify the `.sha256` next to the DMG.
  The checksum proves the download is intact, not who made it.

## Reporting a problem

Open a GitHub issue. For something you think is exploitable, use the repository's "Report a vulnerability"
(Security tab) so it is not public before it is fixed.
