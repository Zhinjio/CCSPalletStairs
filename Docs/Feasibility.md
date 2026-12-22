# Pallet Stairs: feasibility and effort

Written 2026-12-16 01:36 (Mountain). Assessment only: nothing built, installed or deployed.

"Read" means seen in the game files (asset list from retoc, assets extracted to a scratch folder
and their name tables read) or in installed mod code. "Inferred" means reasoned, not yet seen in
game. Anything from general Unreal knowledge is marked as such.

## Verdict

Feasible as a Lua mod in the MiniPallet pattern, with no Unreal editor and no new art: a Market
item delivers a tagged vanilla object, and the mod builds the stairs onto it at runtime from the
vanilla pallet mesh, plus one invisible sloped collision box to walk on. Effort: somewhat more than
MiniPallet (a probe, then about two test builds). It should wait until MiniPallet's load-timing
test (ask mp-early) answers whether tags and runtime changes hold through save/load, since this
mod rests on the same two things.

## Game facts

- **The game already sells a ladder (read).** `DA_Market` references `BP_Ladder`, which has its
  own Market icon (`T_market_Ladder_big`), a `PlayerSensor` overlap, and calls
  `SetMovementMode` / `SetMoveInputRestricted` on the player: a climbable, pick-up-able object.
  Worth a look if it is not already known; it may already cover some of the need. It does not
  give a walkable slope you can carry things up.
- **There are stair meshes in the game (read)**: `SM_StraightStair`, `SM_StairL`, `SM_StairR`,
  `SM_TubeStair` under `Art/Environment/GasholderEnv`. `SM_StraightStair` has collision
  (`BodySetup`, `BlockAll`) but uses plain gray placeholder materials (`MI_Simple_MidGray`,
  `MI_Simple_DarkerGray`), so it is probably level blockout and would look out of place (inferred,
  not seen in game).
- **A vanilla pallet** is `BP_Pallet_C`, mesh `SM_Pallet`, a physics object with container
  behavior (see `CCSMiniPallet/Docs/Feasibility.md`).
- **Walking up steps (general Unreal knowledge, unverified for this game):** a character walks up
  a ledge no taller than its `MaxStepHeight` (engine default 45 cm) and up a slope no steeper than
  its walkable floor angle (default about 44.8 degrees). Mark's hand-built pallet steps work, so
  a pallet's height is under this game's step height (inferred). The probe reads the real values
  from the player's movement component.

## How the stairs would be built (option A)

1. **Market item**: a copy of an existing product with its own id, name, price and a marker tag
   (the MiniPallet / bm_more_containers pattern).
2. **Carrier**: the delivered object is a vanilla class, so it can be picked up, moved and fixed
   with the gun like any other object, and the game saves it. Which class is the first probe
   question: a pallet carries container behavior (things dropped on the stairs would be "stored"
   on them, and SmartPallets would treat them as a pallet), so a plain object without a container
   component is better if one fits (inferred).
3. **Look**: the mod adds static mesh components with `SM_Pallet` to the carrier at stepped
   offsets, matching Mark's description. Visual only, no collision.
4. **Walking surface**: one invisible box collision, rotated to the stairs' slope, that the player
   walks up like a ramp. Smooth to climb, and it does not depend on step height. This is the
   common trick for stairs in games (general knowledge). Steps with real per-pallet collision are
   the fallback if the ramp feels wrong.
5. **Save/load**: added components are not saved (inferred, as MiniPallet assumes for scale). The
   mod rebuilds them on every load from the tag, the way MiniPallet re-shrinks.
6. **Without the mod**: the stairs become their plain carrier object again. No broken save
   (inferred).

## Risks

- **Load timing (the main one)**: MiniPallet found that changes applied after the game lays out
  an object on load make stacks push apart. Stairs that gain a large collision a second after load
  could shove whatever is next to them. MiniPallet 0.1.4's hook test shows which hook fires early
  enough; this mod would use the same one.
- **Physics**: the carrier simulates physics; a big collision welded to it makes it heavy and
  awkward to carry, and the player walking on it may nudge it. Fixing it with the gun should hold
  it (inferred). The mod could also stop physics on the stairs once placed.
- **Pick-up**: carrying a long, tall object may clip into walls or the player. The pick-up
  behavior with added components is unknown until probed.
- **Adding components from Lua**: UE4SS can call `AddComponentByClass` and set meshes and
  transforms; I have not yet done it in this game (unverified here). The probe proves it first.

## Other options

- **B. Cooked Blueprint and new mesh (`BP_PalletStairs`)**: a real stairs object with its own mesh
  and collision. Needs the Unreal 5.4 editor to author and cook a mesh (UAssetGUI cannot), plus a
  Blueprint clone, which MiniPallet's notes rate as a hard clone. Other mods would not know the
  class, and removing the mod leaves saved objects of a missing class. Not recommended.
- **C. Vanilla stair mesh**: option A with `SM_StraightStair` as the visual and its own collision
  instead of pallets. Less work than building from pallets, but the gray placeholder look is
  likely wrong. A one-key test in the probe can show it.

## The look (Mark, 2026-12-16)

The way Mark builds pallet stairs by hand, made into one object:

- Each step is a pallet at MiniPallet's footprint (half length, half width) and the vanilla
  pallet's full height, with the vanilla textures. MiniPallet's width suits a stair; a full
  pallet's height is low enough to walk up without jumping.
- Each step sits on the one below, shifted forward about 40% of its length. The middle of its three
  support runners must rest fully on the step below. Tune the shift in game.
- 6 to 8 steps.
- The high end is held up by a mini pallet standing on end at the back, as a support. Its size
  sets the number of steps that fits. Tune in game.
- The ladder is "almost unusable as is", hard to position and too long; it is no substitute.

Not yet measured: the pallet's height and runner spacing. Whether a mini pallet on end gives 6 to
8 steps depends on those: the mini pallet's length (about 48 cm, inferred from the 96 cm stack box)
divided by one step's rise. If that gives fewer than 6, the support could be a full-size pallet on
end instead. The probe measures `SM_Pallet` first.

## Load timing update (2026-12-16)

MiniPallet 0.1.6 fixed the load "explosion" in Mark's test by applying its change at pallet
startup, matching by the marker tag alone. This mod builds its steps at the same hook (see
`D:\Dev\CCSMiniPallet`, 0.1.7). MiniPallet is shelved (Mark, 2026-12-16), but its resize fix is
meant for reuse here. Also learned there: content on a pallet ignores the pallet's scale.
Technique, verified in game there: change a saved actor inside `RegisterHook` on its Blueprint's
own `<class path>:Initialize` or `:ReceiveBeginPlay` (fires once per actor on load). Not later from
a scan, and not the native `InteractiveObject:Initialize` hook. Details: memory file
`minipallet.md`.

## Decisions (Mark, 2026-12-16)

- Build option A.
- The stairs must not act as a real pallet or collect items dropped near them.

## Carrier (read 2026-12-16)

`BP_Crate` is sold in the Market (`DA_Market`) and is one static mesh (`SM_crate`) with physics and
no container components. `BP_KitchenTable` is the same shape. `BP_Mattress` is a container; the
ladder has a climbing sensor. So the stairs are a tagged crate whose own mesh becomes the bottom
pallet, with the other pallets and the ramp added to it. No pallet class is involved, so no
container logic and no pallet-aware mod sees them (inferred).

## Probe 0.0.1 (built 2026-12-16, not installed)

Test keys only: Shift+F8 measures (pallet mesh box, player step height and walkable slope, the
object in view), Shift+F9 turns the object in view into stairs and back, Shift+F10 ramp on/off,
Shift+F11 turns the climbing direction. Steps and support are static mesh components added with
`AddComponentByClass`, welded to the root, with their own (absolute) scale; the ramp is a box that
blocks only the player's collision channel. Test steps in `README.md`.

## Plan if approved

1. Probe (hotkeys, test save backup): build stairs on the object in view; read the player's step
   height and slope limit; check walking, gun-fixing, pick-up and save/load.
2. Build: Market item, tag pak, config (layout, price), `PalletStairs-test.zip`.

## Probe result (Mark, 2026-12-16 11:25)

"Damn near perfect": the look is right (3 steps with a mini pallet support: support/step 2.73;
each step 18.3 cm up and 20.0 cm forward, slope 42.5 deg; pallet step 50 x 50 cm), positioning and
the freeze gun work, the ramp outline was faintly visible. Only the bottom pallet can be grabbed
(acceptable to Mark) and only it collided with other objects, so the stairs could be shoved into
things. Cause (inferred): the parts were welded while attaching, before they had a mesh and a
place. 0.1.0 welds each part after it is set up, and logs the mass before and after.

## 0.1.0-test (built 2026-12-16, not installed)

Market item (crate copy with the tag), tag pak, tagged crates built as stairs, ramp outline off.
BP_Crate has no Blueprint Initialize or BeginPlay, so MiniPallet's early hook cannot be used; this
build tries the native InteractiveObject Initialize and a scan right after SaveSubsystem:Load, with
scans as the fallback, and logs which one built each set of stairs.

## 0.1.0 result and 0.1.1 (Mark, 2026-12-16 11:38)

- Collision is unchanged in 0.1.0 (still only the bottom pallet collides with objects). Mark: it
  should stay that way. No further collision work.
- The back support pallet is flipped (pitch -90 instead of 90), so its solid deck faces out the back
  and its three runners face the steps. Built as 0.1.1-test, not installed.

## 0.1.0 delivery launch and 0.1.2 (2026-12-16 11:46)

Mark: a delivered set of stairs landed with its end inside the floor and was flung across the
warehouse. Log: WeldTo failed on every part from Lua ("UObject instance is nullptr"), so the added
pallets were unwelded parts with collision, moved along with the crate but not part of its body
(inferred cause of the launch). 0.1.2 welds by attaching each pallet again with welding once it is
in place, checks the weld (a welded part reports the crate's simulating body), and turns collision
off on any pallet that did not weld, so the fallback is the probe's "only the bottom collides".

## Tuning, 0.1.3 (Mark, 2026-12-16 11:48)

- Step shift 45% of a pallet's length (was 40%). Read as the forward shift Mark first called 40%,
  not as 45% overlap (a 55% shift would put the middle runner off the step below).
- 4 steps (one more than the support's height gives), so the support sits wholly below the top step.
  Expected from the 0.1.0 log numbers: about a 4.9 cm gap between support and top step, slope about
  39 degrees (inferred, check the BUILD line).

## 0.1.3 result and 0.1.4 (Mark, 2026-12-16 11:53)

- Welding failed again (0.1.3 log: 0 welded, 4 not welded), so upper pallets had no collision.
  Collision options put to Mark: A base only; B upper pallets block only the player; C full
  collision while frozen with the freeze gun (game's frozen state assumed to stop simulation:
  untested); D one solid body (third welding attempt or a hidden collision mesh, uncertain).
- On load, stairs were rebuilt by a scan when the crates appeared, not by either load hook.
- 0.1.4: steps turned a quarter turn (climb along +Y), support stretched to reach the top step.

## Collision: option C, 0.1.5 (Mark, 2026-12-16 11:57)

Shift+F8 on frozen stairs: root "simulating false" (measured). Mark chose C: the upper pallets and
the support collide only while the crate does not simulate (frozen) and is not tagged
Object.Status.PickedUp; otherwise they are looks only. Checked four times a second; each change is
logged as `SOLID on/off`. Welding removed. Risk (inferred): freezing the stairs while they overlap a
loose object turns collision on inside it, which may push that object out.

## 0.1.5 result (Mark, 2026-12-18 10:35)

Delivered set landed upright and was not thrown; reload rebuilt both stairs frozen and solid;
pickup and put-down switched SOLID off and on (log). Mark: "working pretty much as desired".
Next: Market picture. The product struct has CustomIcon/bCustomIconSet and
CustomDescription/bCustomDescriptionSet (read from the .usmap and W_MarketProduct); NewCurrencyCore
loads PNGs at runtime with KismetRenderingLibrary ImportFileAsTexture2D. Options put to Mark:
vanilla pallet icon (T_market_Pallete_big) or a cropped in-game screenshot of the stairs.

## Market picture, 0.1.6 (2026-12-18 10:39)

Mark chose a picture of the stairs and sent a screenshot (kept as `Art/IconSource.png`). Cut out by
saturation (wall and floor under 0.08, wood about 0.45), small holes filled, 512 x 512 with a
transparent background: `Mod/PalletStairs/Icon/PalletStairsIcon.png`. The mod loads it with
ImportFileAsTexture2D and sets CustomIcon; whether CustomIcon takes a runtime texture is untested
(the ICON log line says). Description set from config, draft wording awaiting Mark.

## Next: 7-step stairs (Mark, 2026-12-18 10:42), not started

A second Market item, "7 step pallet stair": 7 steps. The back support is three pallets lying flat,
stacked as a base, with one pallet on end on top of them (instead of two pallets on end).
Arithmetic (from the 0.1.5 numbers, inferred): top step underside 6 x 18.3 = 109.8 cm; three flat
pallets 54.9 cm plus one on end stretched to 54.9 cm fills it exactly. Mark will send a picture once
it is in game. Do not build until Mark has 0.1.6 in game (his instruction).

## 0.1.6 crash on load, 0.1.7 (2026-12-18 10:43)

0.1.6 crashed the game at load (minidump symbolized with cdb): UE4SS!LuaType::push_softobjectproperty
from a Lua struct field set, i.e. `item.CustomIcon = tex`. CustomIcon is a soft object property and
UE4SS 3.0.1 cannot set one from Lua; pcall does not catch the access violation. 0.1.7 turns the icon
off (description kept). Next idea, untested: hook the Market's GetProductIcon and return the texture
there, after checking its parameter types in the game files.

## Market picture the currency mod's way, 0.1.8 (2026-12-18 10:52)

NewCurrencyCore ships a cooked one-product data asset (DA_<CODE>_Market) with the icon set, loads it
with LoadAsset_Blocking and appends `own.Products[1]` to the Market (compendium.lua addProduct).
0.1.8 does the same: `Tools/BuildMarket.sh` builds Dist/PalletStairs_Market_P (IoStore) with
T_market_PalletStairs (a clone of the 983 x 983 uncompressed avatar T_SIR9000copper, pixels from
`Art/PalletStairsIcon.png`, via the NewGangs tools) and DA_PalletStairs_Market (`Tools/MakeMarket.py`:
DA_Market trimmed to the crate's product, our product id, bCustomIconSet and CustomIcon). The script
appends that product, then sets name, description, price and tag as before; without the container
it falls back to copying the crate's product. Round trip checked with UAssetGUI tojson; untested in
game, including whether the Market shows the icon's transparent background as transparent.

## 0.1.8 crash, 0.1.9 (2026-12-18 10:51)

0.1.8 crashed at load: LowLevelFatalError AsyncLoading2.cpp:1905, message found in the minidump's
memory: "ObjectSerializationError: ... DA_PalletStairs_Market: Bad name index 376/366". MakeMarket.py
appended the new names after NamesReferencedFromExportDataCount (364), and retoc's zen package keeps
only that block, so the icon path names did not exist in game. Fixed: new names are inserted inside the
block and the count raised. BuildMarket.sh now unpacks the built container again and fails unless the
icon path reads back (the 0.1.8 container reads back as "376"/"377", so the check catches it).

## Missing Market item, 0.1.12 (2026-12-18 11:06)

0.1.9 to 0.1.11: log says "SHOP added", but the item is not in the Market, and Shift+F7 finds no product
with our id in MarketData (239 products, crate present). Opening the old stairs order crashed the game
(null product lookup in game code). bm_more_containers injects products the same way and has
`CustomDescription` assignment commented out: "CustomDescription currently breaks object". We set it
from Lua since 0.1.6. 0.1.12 cooks the name and description into DA_PalletStairs_Market (TextProperty,
HistoryType Base) and sets only price and tag from Lua. Untested. Mark's 0.1.9 order line showed our
picture with a black background (alpha ignored there).

## Item visible, 0.1.14 (Mark, 2026-12-18 11:11)

0.1.12 (name and description cooked, not set from Lua) shows "Pallet Stairs" in Misc at 80 with our
picture (Mark's screenshot), so the Lua CustomDescription write was the cause. The Shift+F7 dump still
did not find our id; the dump, not the product, is suspect (0.1.13 logs more). The icon had a black
background: AvatarTexture.py turns alpha off and on, making every pixel opaque. 0.1.14 writes the
pixels with Tools/IconTexture.py, which keeps alpha and colors transparent pixels with the tile purple
srgb(109,57,127). Untested: whether the unbought "?" outline uses the alpha.

## 7-step stairs, 0.2.0 (Mark's go, 2026-12-18 11:14)

Second Market item "7 Step Pallet Stairs" (id {367700B0-9640-4E30-99CE-9C6F114E8DB4}, tag
Object.Property.PalletStairsTall, Market file DA_PalletStairsTall_Market). Seven steps; under the back,
three pallets lie flat (same footprint as the top step, stacked from the floor) and one pallet stands on
end on top of them, stretched to the top step's underside (55 cm). Price: config tall.priceFactor 2.0
(160 at the crate's 80), my pick. Picture: the 4-step one until Mark sends a 7-step screenshot.
Description: my draft, pending Mark. Shift+F9 now cycles crate -> 4-step -> 7-step -> crate.
Cooked text keys are now per asset (md5 of package + field), so the two items do not share keys.
Untested in game.

## Weld experiment, 0.3.0 (Mark: "try 1", 2026-12-18 12:39)

Goal: the whole stairs collide all the time (Mark wants this before publishing). Unreal auto-welds a
primitive into its attach parent's body when the primitive's physics state is created while attached
(recalled from engine source, unverified for 5.4). 0.3.0 switches each upper pallet's collision off and
on while the crate simulates and is not held, up to 3 tries per build. A welded part reports
IsSimulatingPhysics true (it answers with the parent's body), an unwelded one false; the log line is
"WELD try n: k of m pallets welded, mass a -> b". If not all weld, option C stays (solid only while
frozen). Config `weld = false` turns the experiment off. Untested.

## 0.3.0 result, 0.3.1 (2026-12-18 12:52)

0.3.0 log: every set welded on the first try (4-step: 4 of 4, mass 150 -> 221.63; new 7-step: mass
150 -> 327.17). Mark: no set collides except the bottom (front) step; which test he used (held
placement or loose objects) is asked. 0.3.1: the 7-step item gets its own picture from Mark's
screenshot (`Art/IconTallSource.png` -> `Art/PalletStairsTallIcon.png`, texture T_market_PalletStairsTall).

## Carry collision: A then B (Mark, 2026-12-18 17:56)

Mark: welded stairs collide fully when placed; only while carried does nothing but the bottom pallet
stop at walls. Not a big deal to him, but try A (probe) and B (carry-time box). 0.3.2 adds the probe
(config carryProbe): on pickup and release it logs the root's and a welded pallet's collision settings
and physics state, then the location and root collision every 0.25 s for 2 s while held, and once per
session the player's PickupCharacterComponent properties and the object's pick/grab fields.

## Probe result (Mark, 2026-12-18 22:52)

Carried 7-step stairs into a wall and dropped them; they ended suspended at an angle inside the wall.
Log: while held, the game sets collision enabled 0 on the root and on the welded pallets (type 5,
profile Custom, sim false); on release, enabled 3, sim true. So carrying has no physical collision at
all. Walls stop the bottom step through the game's own traces: PickupCharacterComponent has
bCheckForPickupCollision=true, PickupTracePreset (ComponentTracePreset) and DropPreviewTracePreset
(DirectedComponentTracePreset); these trace the crate's own component shape, not welded parts
(inferred). The stuck drop is new with welding: the welded pallets come back solid already inside the
wall. Options put to Mark: B2 (on release, if an upper pallet starts inside something, keep it
non-solid until moved) and B1 (while held, swap the root's collision for a box around the stairs).

## 0.4.0: drop safety (B2) and release prep (2026-12-22)

B2 chosen over B1 for now (2026-12-22): B1
(carry-time box) is not built. Drop safety: every 0.25 s while held, while the stairs move, or while
any pallet is ignoring, each upper pallet gets a zero-length BoxTraceSingle (Visibility channel, self
ignored) over its box shrunk by `clearMargin` (3 cm). Inside something: its responses are saved and
set to Ignore for all channels; clear again: restored. Log line `CLEAR n of m upper pallets inside
something`. Unverified: that response changes on a welded child update the parent body's shapes, and
that the first tick after release comes before the push-out (the responses are already Ignore while
held, so the release itself should not push). `carryProbe` now defaults off. README rewritten for
release; Nexus page draft in `Docs/NexusPage.md`.
