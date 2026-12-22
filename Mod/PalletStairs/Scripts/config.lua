-- PalletStairs settings. Changes take effect at the next game start.
return {
    -- The Market item. Stairs are delivered as a crate carrying the PalletStairs tag; the mod builds
    -- every tagged crate as stairs. Ordinary crates are left alone.
    shopItem = true,
    shopName = "Pallet Stairs",
    -- The Market name and description are cooked into PalletStairs_Market_P (Tools/BuildMarket.sh);
    -- shopName is used only if that file is missing.
    priceFactor = 1.0,   -- share of the vanilla crate's price
    price = nil,         -- a number here overrides priceFactor
    -- Fixed identity of the Market item, so the Market keeps its stock across sessions.
    productId = "{1FD89078-F12C-4BE3-BF2A-35B43F962608}",

    -- The second Market item, 7-step stairs (Mark, 2026-12-18): three pallets lie flat under the back
    -- and one stands on end on top of them as the support. Its own tag and Market file.
    tall = {
        shopItem = true,
        shopName = "7 Step Pallet Stairs",
        steps = 7,
        base = 3,            -- pallets lying flat under the back, below the support
        priceFactor = 2.0,   -- share of the vanilla crate's price (11 pallets against the 4-step's 5)
        price = nil,
        productId = "{367700B0-9640-4E30-99CE-9C6F114E8DB4}",
    },

    -- Size of each pallet against a vanilla pallet, per axis (X and Y are length and width,
    -- Z is height). Mark, 2026-12-16: mini pallet footprint, full pallet height.
    pallet = { X = 0.5, Y = 0.5, Z = 1.0 },

    -- How far each step moves forward, as a share of one pallet's length (Mark: 40%, then 45%).
    shift = 0.45,

    -- Number of steps (Mark, 2026-12-16: one more than the 3 the support gives, so the support sits
    -- wholly below the top step). nil: as many as the support pallet at the back is tall.
    steps = 4,

    -- The support at the back stands on end. Its size against a vanilla pallet, like pallet above.
    support = { X = 0.5, Y = 0.5, Z = 1.0 },
    -- Stretch the support's long side so it reaches exactly the underside of the top step (no gap).
    supportFit = true,

    -- Climbing direction against the bottom pallet: "+X", "+Y", "-X" or "-Y". Mark, 2026-12-16: the
    -- steps turned a quarter turn from 0.1.3's "+X".
    direction = "+Y",

    -- The upper pallets collide only while the stairs are frozen with the freeze gun and not held
    -- (option C, Mark 2026-12-16); otherwise only the bottom pallet collides. false: never.
    frozenCollision = true,
    -- Experiment (0.3.0): weld the upper pallets into the crate's physics body while it is loose, so the
    -- whole stairs collide all the time. Pallets that do not weld stay solid only while frozen.
    weld = true,
    -- Test: log what the game changes while stairs are carried (for the carry-time collision fix).
    carryProbe = false,
    -- Drop safety: an upper pallet left inside a wall or object (it can happen while carrying, since the
    -- game checks only the bottom step) ignores collision until it is clear, so the stairs never stick or
    -- get flung. clearMargin: cm of resting contact that does not count as inside.
    dropSafety = true,
    clearMargin = 3,

    -- The invisible ramp that the player walks up (blocks only the player).
    ramp = true,
    rampThickness = 2.0,  -- cm
    showRamp = false,     -- draw the ramp's outline (test)

    -- Test keys, on the object you look at. They write to UE4SS.log (lines start with
    -- [PalletStairs]). nil disables a key. modifiers: "SHIFT", "ALT", "CONTROL", combined like
    -- "SHIFT ALT", or "" for none. Ctrl also crouches, so the default is Shift.
    modifiers = "SHIFT",
    marketKey = "F7",    -- write the Market's view of the stairs product and the crate's
    inspectKey = "F8",   -- write what the mod sees: the object, the pallet mesh, your step limits
    buildKey = "F9",     -- crate in view: tag it as stairs (kept through saves), or untag it
    rampKey = "F10",     -- stairs in view: ramp on or off (this session only)
    turnKey = "F11",     -- stairs in view: turn the climbing direction (this session only)

    verbose = false,
}
