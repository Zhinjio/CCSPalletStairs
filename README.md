# Pallet Stairs

A UE4SS Lua mod for Cash Cleaner Simulator. It adds two Market items, **Pallet Stairs** (4 steps)
and **7 Step Pallet Stairs**, built from mini pallets the way you would stack them by hand. Buy them,
carry them where you need them, and walk up. Design notes and the history of every decision:
`Docs/Feasibility.md`. Nexus page draft: `Docs/NexusPage.md`.

## Requirements

- UE4SS (tested with v3.0.1).

## Install

Install `Dist/PalletStairs-test.zip` with Vortex. It holds the Lua mod (`ue4ss/Mods/PalletStairs`),
`PalletStairs_P.pak` (two gameplay tags) and the `PalletStairs_Market_P` container (the Market
entries with their pictures, names and descriptions).

## How it works

- Each Market item is a copy of the vanilla crate's product with its own id, picture, name, price and
  a tag (`Object.Property.PalletStairs` or `Object.Property.PalletStairsTall`). Stairs arrive as a
  tagged crate; ordinary crates stay crates.
- Every tagged crate is built as stairs: its mesh becomes the bottom step (mini pallet footprint, full
  pallet height), more pallets go up and forward 45% of a pallet per step, and a pallet on end
  supports the back. The 7-step stairs stand the support on three pallets lying flat. An invisible
  ramp that only the player walks on makes climbing smooth.
- The upper pallets are welded into the crate's physics body, so the whole staircase collides with
  objects once it is set down. If welding fails, they collide only while the stairs are frozen.
- While carried, the game checks only the crate's own model (the bottom step) against walls. Drop
  safety: an upper pallet that ends up inside a wall or object ignores collision until it is clear,
  so the stairs never stick in a wall or get thrown.
- No pallet class is involved: nothing is collected, and pallet-aware mods do not see the stairs.

## Settings

`Mod/PalletStairs/Scripts/config.lua`, read at game start: Market items and prices, pallet size,
step shift and count, direction, ramp, collision options (`weld`, `frozenCollision`, `dropSafety`,
`clearMargin`) and test keys.

Test keys (Shift plus): F7 writes the Market's view of the products, F8 what the mod sees on the
object in view, F9 turns the crate in view into stairs and cycles crate, 4-step, 7-step, F10 ramp on
or off, F11 turns the climbing direction. All write to `UE4SS.log` with lines starting
`[PalletStairs]`.

## Known limits

- Only the bottom step can be grabbed.
- While carried, only the bottom step stops at walls (see drop safety above).
- A delivered or loaded crate may show as a crate for a moment before it becomes stairs.
- Removing the mod with stairs in a save: untested. Expected: they load as plain crates.

## Build

`bash Tools/BuildMarket.sh` (only when the Market entries or pictures change: needs UAssetGUI and
retoc, plus game files extracted
locally into `Build/Json` that are not in this repo), then `python -I Tools/Build.py`, which writes `Dist/PalletStairs_P.pak` and
`Dist/PalletStairs-test.zip`.
