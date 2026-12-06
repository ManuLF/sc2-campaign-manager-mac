# For campaign makers: packaging a campaign

The manager reads the same layout as the Windows SC2 Custom Campaign Manager, so one zip works on both.

## Zip layout

```
MyCampaign.zip
├── metadata.txt            <- required
├── Mission01.SC2Map        <- the campaign's maps and files
├── ...
├── MyCampaign.SC2Mod/      <- optional dependencies (folders or files ending in .SC2Mod)
└── lotvprologue/           <- optional, Legacy of the Void prologue maps
```

`metadata.txt` may also be inside one sub-folder. Everything next to it is installed.

## metadata.txt

Plain text, one `key=value` per line (UTF-8, UTF-16 or Windows-1252):

```
title=My Campaign
author=Your Name
version=1.0
campaign=Wings of Liberty
desc=One or two sentences shown in the manager.
```

`campaign` is matched by keywords, case-insensitively:

| Campaign | Keywords | Installed into |
|---|---|---|
| Wings of Liberty | wings, liberty, wol | `Maps/Campaign` |
| Heart of the Swarm | heart, swarm, hots | `Maps/Campaign/swarm` |
| Legacy of the Void | legacy, void, lotv | `Maps/Campaign/void` |
| Nova Covert Ops | nova, covert, ops, nco | `Maps/Campaign/nova` |

Use a new `version` for every release. When someone imports a zip with the same `title` and `campaign` as one in
their library, the manager treats it as an update: the old copy goes to the Trash and the new one replaces it.

## What the manager does with your zip

1. Unpacks it into `Maps/CustomCampaigns/<zip name>` (zips with `..` or absolute paths are refused; symbolic links are removed).
2. Moves every `*.SC2Mod` to the game's `Mods` folder and remembers which campaign needed it.
3. Moves a `lotvprologue` folder to `Maps/Campaign/voidprologue`.
4. On **Activate**, copies the folder that contains `metadata.txt` into the target folder above.
5. On **Delete**, removes the campaign and any `.SC2Mod` that no other campaign uses.

Players start your campaign from the game's normal Campaign menu, so keep the original mission names and slots.
