# Installing

## Requirements

- macOS 13 (Ventura) or later, Apple silicon or Intel.
- StarCraft II installed from Battle.net, by default in `/Applications/StarCraft II`.

## Install

1. Download `SC2-Campaign-Manager-<version>.dmg` from the Releases page.
2. Open it and drag **SC2 Campaign Manager** onto **Applications**.
3. Open it (see the next section for the first launch).

You can check the download with the `.sha256` file next to it:

```bash
shasum -a 256 -c SC2-Campaign-Manager-<version>.dmg.sha256
```

## First launch: "Apple could not verify…"

The app is free and open source, so it is **not notarized** (that needs a paid Apple Developer account).
macOS therefore blocks the first launch. Allow it once:

**macOS 15 (Sequoia) or later**
1. Double-click the app. When the warning appears, click **Done**.
2. Open **System Settings → Privacy & Security** and scroll to the Security section.
3. Click **Open Anyway** next to "SC2 Campaign Manager", then confirm.

**macOS 13 or 14**
Right-click (or Control-click) the app, choose **Open**, then **Open** again.

**Any version, with Terminal**

```bash
xattr -dr com.apple.quarantine "/Applications/SC2 Campaign Manager.app"
```

If you do not trust a binary you cannot inspect, build it yourself in one command (see "Build" in the README).
The whole source is in this repository and needs only the Xcode Command Line Tools.

## If the game is not in /Applications/StarCraft II

Click **Change…** in the app and choose the folder that contains `StarCraft II.app`. The choice is remembered.

## Updating

The app checks GitHub once a day for a newer release (betas included) (only if the build was made with a repository configured)
and shows an **Update available** banner. Download the new DMG and replace the app in Applications.
Your campaigns and settings are kept. **SC2 Campaign Manager → Check for Updates…** checks right away.

## Uninstalling

1. In the app, click **Deactivate** on every campaign that shows MODDED. This brings Blizzard's campaigns back.
2. Quit the app and drag it to the Trash.
3. Optional, to remove everything it created:
   - `/Applications/StarCraft II/Maps/CustomCampaigns` (your library)
   - the `.SC2Mod` files in `/Applications/StarCraft II/Mods` that came with your campaigns
   - the settings: `defaults delete local.unofficial.sc2-campaign-manager`

## Troubleshooting

| Problem | What to do |
|---|---|
| The campaign does not appear in game | Make sure it shows **ACTIVE** in the app. In game go to Campaign → the campaign it replaces → **New Campaign**. There is no separate menu. |
| Missions fail to load or the game crashes | A dependency is probably missing. Import the zip again, click **Reinstall**, restart the game. |
| "Could not delete campaign file" | Quit StarCraft II completely (also check the Battle.net launcher) and try again. |
| "Campaign files missing" banner | A game update or Battle.net "Scan and Repair" removed them. Click **Reinstall**. |
| The app cannot write to the game folder | Check that your user can modify `/Applications/StarCraft II` (Finder → Get Info → Sharing & Permissions). |
| Something else | Click **Copy** in the console and paste the log into a bug report. |
