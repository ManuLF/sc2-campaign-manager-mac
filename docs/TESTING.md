# Tested campaigns

Mac results, played in game on macOS with StarCraft II from Battle.net. Please report yours with an issue
(include the log from the console's **Copy** button).

| Campaign | Replaces | Version | Result |
|---|---|---|---|
| Raynor has Gone Rogue(like)! (Redfrog) | Wings of Liberty | 1.09.5 | Works: imported, activated, loads from Campaign → Wings of Liberty → New Campaign |
| (none yet) | Heart of the Swarm | | Untested |
| (none yet) | Legacy of the Void (with prologue) | | Untested |
| (none yet) | Nova Covert Ops | | Untested |

The file logic for all four campaigns is covered by `./test.sh` against a fake game folder, but only a real
game run proves that StarCraft II loads `swarm`, `void`, `voidprologue` and `nova` from those folders on a Mac.

## Checklist for testing a campaign

1. Import the zip, activate it, and check the panel shows **ACTIVE**.
2. Launch the game, open the campaign from its normal menu, and play the first mission.
3. Deactivate and confirm the original campaign is back.
4. Import the zip again (update path), then Delete it and check `Mods` is cleaned.

Tried it on another campaign? Open a [campaign test report](../../issues/new?template=campaign-test-report.yml).
