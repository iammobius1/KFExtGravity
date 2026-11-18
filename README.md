# Gravity and flight

A server-side Killing Floor 1 survival mutator. Choose a fixed preset, draw one for the match, or draw one per combat wave. Players use the stock client's flight controls.

| Fresh-install preset | Map gravity | Living players |
| --- | ---: | --- |
| Standard | 100% | Walk |
| Moon | 32% | Walk |
| Flight | 100% | Fly |

By default all three are in the per-wave pool, combat announces the selection, and trader time restores map gravity. In flight, look up or down and move forward to climb or descend. Walls still block movement.

## Install

1. Extract the release's `System/KFExtGravity.u` and `System/KFExtGravity.ucl` into the dedicated server's `System` directory.
2. Add `KFExtGravity.GravityWaves` to the map URL's `?Mutator=` list or select **Gravity and flight** in WebAdmin. If map voting supplies a mutator list, include it there too.
3. Load the map. Change settings in **Gravity and flight** under WebAdmin or ModernAdmin. For file-based configuration, copy [the example](KFExtGravity.ini.example) to `System/KFExtGravity.ini` while the server is stopped.

Leave the package out of `ServerPackages`. The server runs the mutator and stock clients already have the required physics and movement states. The stock game's usual custom-mutator progression rules apply.

## Configure

Each preset has a gravity percentage (0–200) and a player-flight switch. Gravity scales the map's original values, including low-gravity maps. An empty tag list affects ordinary physics volumes. Enter comma-separated map volume tags to limit its reach. Water and damaging or destructive volumes keep their settings. Player flight is map-wide. Zero gravity permits continued drift after a jump. A zero-gravity jump pad retains its original launch velocity.

In random modes the pool accepts `Standard,Moon,Flight` in any combination. Each distinct entry has equal odds. An empty or invalid pool uses the fixed preset. A per-match draw lasts through the boss. Pool and preset edits take effect when the next preset is selected or applied.

| When flight ends | Airborne player behavior |
| --- | --- |
| Normal fall | Ordinary fall damage applies. |
| Protect first landing (default) | The first landing waives impact damage. A harmless landing consumes the protection too. Water, death and a new life clear it. |
| Teleport to safe ground | Try directly below, then the player's last recorded ground position in this life. If neither qualifies, use first-landing protection. |

The landing warning defaults to three seconds. Set it to zero for immediate handoff. Teleport checks for a walkable surface, headroom, stock environmental hazards and other pawns. Map-specific scripted hazards can still apply. Fall protection covers impact damage only.

[Build from source](DEVELOPMENT.md) · [GPL-3.0-only](LICENSE)
