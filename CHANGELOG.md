# Changelog

## Unreleased

- Cleanup: the icon is generated at build time instead of stored in the repository, the update repository is no longer hard-coded anywhere (the release workflow sets it), and unused code was removed.

## 1.2.1-beta.3

- The app no longer looks as if it knew which expansions you own: expansion panels with nothing imported say "No custom campaign" / "Empty" instead of "Original Campaign", and "Installed" is now "Active campaign".
- Empty panels have an Import… link (the app cannot see which expansions you own, so it never blocks or hides anything).
- FAQ entry about the expansions.

- Credits: thanks to MajorKaza (contributor to the original CCM) in the About panel and README.
- Campaigns are now pointed to the CCM community Discord instead of SC2Mapster, which I had not verified.

## 1.2.1-beta.2

- About panel (app menu, and a link in the help screen) crediting the original authors, 7thAce and GiantGrantGames.
- Shorter header subtitle so the beta badge fits.

## 1.2.1-beta.1

The app is now labelled **beta**: it has only been tested in game with Wings of Liberty campaigns.
- Beta badge in the header; beta and alpha releases are published as GitHub pre-releases.
- The update check understands pre-releases (a beta is offered to anyone on an older version, and the final release replaces its betas).


## 1.2.0

Security and safety (see docs/SECURITY.md):
- A campaign can no longer name files to delete through a dependency list it ships; only plain `*.SC2Mod` names are accepted and the app writes the lists itself. (Introduced in 1.1.0.)
- Symbolic links in dropped folders are removed, as they already were for zips.
- Zip bombs: archives over 4 GB unpacked or with over 20,000 files are refused, even if they misreport their size.
- Installing copies and checks the campaign in a temporary folder first, so a failed install changes nothing.
- Your own files in the game's campaign folder go to the Trash instead of being deleted.
- The update banner only opens this repository's GitHub pages; automatic update checks can be switched off.

New: size, mission count and readme link for each campaign; issue templates for campaign test reports and bugs.


## 1.1.0

- Importing a campaign that is already in the library now **updates** it: the old copy goes to the Trash instead of old and new files mixing.
- Dependencies (`.SC2Mod`) are tracked per campaign. **Delete** and **Deactivate** remove the ones nothing else needs.
- Warns (with a Reinstall button) when an installed campaign's files disappear, for example after a game update or "Scan and Repair".
- Asks for confirmation before changing campaigns while StarCraft II is running; shows a banner while it runs.
- Progress bar for extracting and installing large campaigns.
- Welcome screen and FAQ; **Copy** button for the log (with versions) for bug reports.
- App icon, VoiceOver labels, optional update check against GitHub releases.
- Free distribution: `release.sh` builds a DMG; GitHub Actions publishes releases on version tags.

## 1.0.0

- First native macOS port: import zips and folders, activate, deactivate, delete, Launch button, SC2-style interface.
