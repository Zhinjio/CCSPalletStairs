-- PalletStairs: stairs built from pallets, as Mark builds them by hand (UE4SS Lua mod, test build).
--
-- Stairs are sold in the Market as "Pallet Stairs": a vanilla crate (BP_Crate: one mesh, physics, no
-- container, read from the game files 2026-12-16) that carries the tag Object.Property.PalletStairs
-- (registered by PalletStairs_P.pak). The mod builds every tagged crate as stairs: the crate's own
-- mesh becomes the bottom step (a pallet at config.pallet size), and more pallets are added, each one
-- step up and config.shift of a pallet's length forward, with a pallet on end at the back as the
-- support, plus an invisible ramp that only the player walks on. No pallet class is involved, so
-- nothing is collected and no pallet-aware mod sees the stairs. Without the mod, stairs are a crate.
--
-- The geometry follows Mark's description (2026-12-16): mini pallet footprint, full pallet height,
-- each step about 40% of a pallet forward with its middle runner on the step below, and a mini
-- pallet on end at the back whose height sets the number of steps. 0.0.1-probe tried it on any
-- object (Mark: "damn near perfect"; only the bottom pallet collided with other objects).

local MOD = "PalletStairs"
local VERSION = "0.4.0-test"
local PALLET_MESH = "/Game/Art/Objects/Pallet/SM_Pallet.SM_Pallet"
local TAG = "Object.Property.PalletStairs"
local TAG_TALL = "Object.Property.PalletStairsTall"
local CRATE = "/Game/Core/Objects/BP_Crate.BP_Crate_C"
local CRATE_CLASS = "BP_Crate_C"
local SMARTPHONE = "/Game/Core/Smartphone/BP_SmartphoneSubsystem.BP_SmartphoneSubsystem_C"

local cfg = require("config")
local H = require("UEHelpers")

-- The two Market items (Mark, 2026-12-18: a 7-step version as a second item). Each is a crate with
-- its own tag; the tag says which stairs to build. "base" is how many pallets lie flat under the back
-- before the support pallet on end: 7 steps would need two pallets on end, so Mark asked for three
-- flat pallets as the floor with one on end on top.
local tall = cfg.tall or {}
local VARIANTS = {
    { key = "short", tag = TAG, steps = cfg.steps, base = 0, productId = cfg.productId,
      name = cfg.shopName or "Pallet Stairs", price = cfg.price, priceFactor = cfg.priceFactor or 1.0,
      asset = "/Game/Mods/PalletStairs/DA_PalletStairs_Market.DA_PalletStairs_Market" },
    { key = "tall", tag = TAG_TALL, steps = tall.steps or 7, base = tall.base or 3, productId = tall.productId,
      name = tall.shopName or "7 Step Pallet Stairs", price = tall.price, priceFactor = tall.priceFactor or 2.0,
      asset = "/Game/Mods/PalletStairs/DA_PalletStairsTall_Market.DA_PalletStairsTall_Market", off = tall.shopItem == false },
}

local function log(msg) print("[" .. MOD .. "] " .. tostring(msg) .. "\n") end
local logged = {}
local function logOnce(key, msg) if not logged[key] then logged[key] = true; log(msg) end end

-- ---------------------------------------------------------------- small helpers
local function unwrap(v)
    if type(v) == "userdata" or type(v) == "table" then
        local ok, kind = pcall(function() return v:type() end)
        if ok and (kind == "RemoteUnrealParam" or kind == "LocalUnrealParam") then return v:get() end
    end
    return v
end
local function valid(v)
    v = unwrap(v)
    if v == nil then return false end
    local ok, res = pcall(function() return v:IsValid() end)
    return ok and res == true
end
local function className(obj)
    local ok, name = pcall(function() return obj:GetClass():GetFName():ToString() end)
    return ok and tostring(name) or "?"
end
local function objName(obj)
    local ok, name = pcall(function() return obj:GetFName():ToString() end)
    return ok and tostring(name) or "?"
end
local function count(arr)
    local ok, n = pcall(function() return arr:GetArrayNum() end)
    return ok and tonumber(n) or 0
end
local function safely(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then log("WARNING " .. name .. ": " .. tostring(err)) end
    return ok
end
local function fmt(v)
    if type(v) == "number" then return string.format("%.2f", v) end
    return tostring(v)
end
local function vec(v)
    local ok, s = pcall(function() return fmt(v.X) .. ", " .. fmt(v.Y) .. ", " .. fmt(v.Z) end)
    return ok and s or "?"
end
local function try(fn, default)
    local ok, v = pcall(fn)
    if ok then return unwrap(v) end
    return default
end

local NONE = FName("None")
local function tagStruct(name) return { TagName = FName(name) } end
local ONE = { X = 1.0, Y = 1.0, Z = 1.0 }

-- ---------------------------------------------------------------- assets
local palletMesh
local function getPalletMesh()
    if valid(palletMesh) then return palletMesh end
    local k = H.GetKismetSystemLibrary()
    local ok, m = pcall(function()
        return k:LoadAsset_Blocking(k:Conv_SoftObjPathToSoftObjRef(k:MakeSoftObjectPath(PALLET_MESH)))
    end)
    if ok and valid(m) then palletMesh = unwrap(m); return palletMesh end
    log("WARNING could not load " .. PALLET_MESH .. ": " .. tostring(m))
end

-- The pallet mesh's local box, in cm at scale 1.
local function meshBox(mesh)
    local ok, b = pcall(function() return mesh:GetBoundingBox() end)
    if ok and b then
        b = unwrap(b)
        local okR, r = pcall(function()
            return { min = { X = b.Min.X, Y = b.Min.Y, Z = b.Min.Z }, max = { X = b.Max.X, Y = b.Max.Y, Z = b.Max.Z } }
        end)
        if okR then return r end
    end
    ok, b = pcall(function() return mesh:GetBounds() end)
    if ok and b then
        b = unwrap(b)
        local o, e = b.Origin, b.BoxExtent
        return { min = { X = o.X - e.X, Y = o.Y - e.Y, Z = o.Z - e.Z }, max = { X = o.X + e.X, Y = o.Y + e.Y, Z = o.Z + e.Z } }
    end
end

local engineClasses = {}
local function engineClass(name)
    if not valid(engineClasses[name]) then engineClasses[name] = StaticFindObject("/Script/Engine." .. name) end
    return engineClasses[name]
end

-- ---------------------------------------------------------------- rotation (Unreal's FRotationMatrix)
local function rotate(p, rot)
    local rad = math.pi / 180
    local sp, cp = math.sin((rot.Pitch or 0) * rad), math.cos((rot.Pitch or 0) * rad)
    local sy, cy = math.sin((rot.Yaw or 0) * rad), math.cos((rot.Yaw or 0) * rad)
    local sr, cr = math.sin((rot.Roll or 0) * rad), math.cos((rot.Roll or 0) * rad)
    local ax = { cp * cy, cp * sy, sp }
    local ay = { sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp }
    local az = { -(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp }
    return {
        X = p.X * ax[1] + p.Y * ay[1] + p.Z * az[1],
        Y = p.X * ax[2] + p.Y * ay[2] + p.Z * az[2],
        Z = p.X * ax[3] + p.Y * ay[3] + p.Z * az[3],
    }
end
-- Box of the mesh at a scale and rotation, around the component's own origin.
local function placedBox(box, scl, rot)
    local lo = { X = math.huge, Y = math.huge, Z = math.huge }
    local hi = { X = -math.huge, Y = -math.huge, Z = -math.huge }
    for _, x in ipairs({ box.min.X, box.max.X }) do
        for _, y in ipairs({ box.min.Y, box.max.Y }) do
            for _, z in ipairs({ box.min.Z, box.max.Z }) do
                local q = rotate({ X = x * scl.X, Y = y * scl.Y, Z = z * scl.Z }, rot)
                for _, a in ipairs({ "X", "Y", "Z" }) do
                    if q[a] < lo[a] then lo[a] = q[a] end
                    if q[a] > hi[a] then hi[a] = q[a] end
                end
            end
        end
    end
    return { min = lo, max = hi }
end

-- ---------------------------------------------------------------- layout
-- Direction the stairs climb, in the object's own frame: 1 +X, 2 +Y, 3 -X, 4 -Y.
local DIRS = {
    { axis = "X", cross = "Y", sign = 1 }, { axis = "Y", cross = "X", sign = 1 },
    { axis = "X", cross = "Y", sign = -1 }, { axis = "Y", cross = "X", sign = -1 },
}

-- config.direction: "+X", "+Y", "-X" or "-Y". The steps' runners run across X, so climbing along Y
-- turns the steps a quarter turn against the climb (Mark, 2026-12-16: "+Y").
local function dirIndex()
    local want = tostring(cfg.direction or "+X")
    for i, d in ipairs(DIRS) do
        if want == ((d.sign > 0 and "+" or "-") .. d.axis) then return i end
    end
    return 1
end

-- Everything in cm, in the frame of the bottom step (the object's root), before its scale.
local function layout(box, dirIndex, v)
    v = v or VARIANTS[1]
    local d = DIRS[dirIndex]
    local p = cfg.pallet
    local a, c, sg = d.axis, d.cross, d.sign
    local L = {}
    L.dir = d
    L.length = (box.max[a] - box.min[a]) * p[a]      -- one step's length along the climb
    L.width = (box.max[c] - box.min[c]) * p[c]
    L.height = (box.max.Z - box.min.Z) * p.Z          -- one step's rise
    L.run = (cfg.shift or 0.4) * L.length             -- how far each step moves forward
    L.ground = box.min.Z * p.Z
    L.crossCentre = (box.min[c] + box.max[c]) / 2 * p[c]

    -- support pallet on end: its long side up, its thickness along the climb
    -- Pitch -90 (0.1.1): solid deck facing out the back, runners toward the steps (Mark, 2026-12-16)
    L.supportRot = { Pitch = -90, Yaw = (a == "Y") and 90 or 0, Roll = 0 }
    local sb = placedBox(box, cfg.support, L.supportRot)
    L.supportHeight = sb.max.Z - sb.min.Z
    L.supportThick = sb.max[a] - sb.min[a]
    L.ratio = L.supportHeight / L.height
    L.steps = v.steps or math.max(2, math.min(12, math.floor(L.ratio + 0.05) + 1))
    local top = L.steps - 1
    L.base = math.max(0, math.min(top - 1, v.base or 0))   -- flat pallets under the back
    local reach = (top - L.base) * L.height                    -- what the support must span
    -- supportFit (0.1.4, Mark 2026-12-16: no gap): stretch the support's long side (its local X, which
    -- stands up) so it reaches exactly the underside of the top step.
    L.supportScale = { X = cfg.support.X, Y = cfg.support.Y, Z = cfg.support.Z }
    if cfg.supportFit and top > L.base then
        L.supportScale.X = cfg.support.X * reach / L.supportHeight
        sb = placedBox(box, L.supportScale, L.supportRot)
        L.supportHeight = sb.max.Z - sb.min.Z
        L.supportThick = sb.max[a] - sb.min[a]
    end

    -- far edge of the top step along the climb
    local far
    if sg > 0 then far = box.max[a] * p[a] + top * L.run else far = box.min[a] * p[a] - top * L.run end
    local sMin = {}
    sMin.Z = L.ground + L.base * L.height
    sMin[c] = L.crossCentre - (sb.max[c] - sb.min[c]) / 2
    sMin[a] = (sg > 0) and (far - (sb.max[a] - sb.min[a])) or far
    L.supportPos = { X = sMin.X - sb.min.X, Y = sMin.Y - sb.min.Y, Z = sMin.Z - sb.min.Z }
    L.overlap = L.supportThick > L.run + 0.5   -- the support would cut into the step below the top
    L.gap = reach - L.supportHeight    -- support top to the top step's underside; < 0 cuts into it
    L.top = top

    -- ramp through the front edge of every step's top
    local nearU = math.min(sg * box.min[a] * p[a], sg * box.max[a] * p[a])
    local u0, z0 = nearU - L.run, L.ground
    local u1, z1 = nearU + top * L.run, L.ground + L.steps * L.height
    local theta = math.atan(L.height, L.run)
    L.slope = theta * 180 / math.pi
    local len = math.sqrt((u1 - u0) ^ 2 + (z1 - z0) ^ 2)
    local t = cfg.rampThickness or 2.0
    local um, zm = (u0 + u1) / 2 - (-math.sin(theta)) * t / 2, (z0 + z1) / 2 - math.cos(theta) * t / 2
    local rp = { Z = zm }
    rp[a] = sg * um
    rp[c] = L.crossCentre
    L.rampPos = rp
    local ext = { Z = t / 2 }
    ext[a] = len / 2
    ext[c] = L.width / 2
    L.rampExtent = ext
    if a == "X" then L.rampRot = { Pitch = sg * L.slope, Yaw = 0, Roll = 0 }
    else L.rampRot = { Pitch = 0, Yaw = 0, Roll = -sg * L.slope } end
    return L
end

-- ---------------------------------------------------------------- stairs on an object
local stairs = {}   -- actor address -> { actor, parts = {components}, orig = {...}, dir, ramp }

local function playerChannel()
    local pc = H.GetPlayerController()
    local ch = try(function() return pc.Pawn.CapsuleComponent:GetCollisionObjectType() end)
    return tonumber(ch) or 2   -- ECC_Pawn
end

local function removeParts(rec)
    for _, comp in ipairs(rec.parts) do
        if valid(comp) then pcall(function() comp:K2_DestroyComponent(comp) end) end
    end
    rec.parts = {}
end

-- One added part: set up while still loose, attached to the root with its own scale and put in place.
-- Welding the pallets into the crate's physics body failed every way tried from Lua (0.0.1 weld on
-- attach, 0.1.0 WeldTo "UObject instance is nullptr", 0.1.2-0.1.3 re-attach with weld). Unwelded parts
-- that collide are moved with the crate without being part of its body: a delivered set of stairs
-- landed with a part inside the floor and was flung across the warehouse (Mark, 2026-12-16 11:46).
-- So (option C, Mark 2026-12-16): the upper pallets collide only while the stairs are frozen with the
-- freeze gun (the crate then does not simulate: Mark's Shift+F8, 11:56) and not held; otherwise they
-- are looks only. A frozen object cannot be flung. See updateSolid.
local function addPart(actor, root, cls, setup, pos, rot, scl, rootScale)
    local tf = { Rotation = { X = 0, Y = 0, Z = 0, W = 1 }, Translation = { X = 0, Y = 0, Z = 0 }, Scale3D = ONE }
    local comp = unwrap(actor:AddComponentByClass(cls, true, tf, false))
    if not valid(comp) then error("AddComponentByClass gave nothing") end
    setup(comp)
    comp:K2_AttachToComponent(root, NONE, 0, 0, 0, false)   -- EAttachmentRule KeepRelative = 0
    comp:SetAbsolute(false, false, true)                     -- scale of its own, not the object's
    comp:SetRelativeScale3D(scl)
    comp:K2_SetRelativeRotation(rot, false, {}, false)
    comp:K2_SetRelativeLocation({ X = pos.X / rootScale.X, Y = pos.Y / rootScale.Y, Z = pos.Z / rootScale.Z }, false, {}, false)
    return comp
end

local PICKED_UP = "Object.Status.PickedUp"
local function hasTagNamed(actor, name)
    local ok, h = pcall(function() return actor.GameplayTags end)
    if not ok or not valid(h) then return false end
    local ok2, res = pcall(function() return unwrap(h):HasTag(tagStruct(name), true) end)
    return ok2 and unwrap(res) == true
end
-- Weld experiment (0.3.0, Mark 2026-12-18 "try 1"): Unreal welds a primitive into its parent's body
-- when its physics state is created while attached under a simulating parent (auto-weld). Earlier
-- tries created the parts first and attached them after. Here each upper pallet's collision is switched
-- off and on again while the crate simulates, which recreates its physics state attached. A welded part
-- reports IsSimulatingPhysics true (it answers with the parent's body); an unwelded one false. Parts
-- that did not weld go back to option C (solid only while frozen), so nothing loose can fling the crate.
local function weldedCount(rec)
    local n = 0
    for _, comp in ipairs(rec.pallets or {}) do
        if valid(comp) and try(function() return comp:IsSimulatingPhysics(NONE) end, false) == true then n = n + 1 end
    end
    return n
end
local function tryWeld(rec)
    if not cfg.weld or rec.welded then return end
    local simulating = try(function() return rec.root:IsSimulatingPhysics(NONE) end, false) == true
    if not simulating or hasTagNamed(rec.actor, PICKED_UP) then return end   -- only while loose
    rec.weldTries = (rec.weldTries or 0) + 1
    if rec.weldTries > 3 then return end
    local massBefore = try(function() return rec.root:GetMass() end, "?")
    for _, comp in ipairs(rec.pallets or {}) do
        if valid(comp) then
            pcall(function() comp:SetCollisionEnabled(0) end)
            pcall(function() comp:SetCollisionEnabled(3) end)
        end
    end
    local n, total = weldedCount(rec), #(rec.pallets or {})
    rec.welded = total > 0 and n == total
    log(string.format("WELD try %d: %d of %d pallets welded, mass %s -> %s", rec.weldTries, n, total,
        fmt(massBefore), fmt(try(function() return rec.root:GetMass() end, "?"))))
    if not rec.welded then rec.solid = nil end   -- let updateSolid put option C back
end

-- Carry probe (0.3.2, Mark 2026-12-18 "try A and B"): placed welded stairs collide fully, but while
-- carried only the bottom pallet stops at walls. This logs what the game changes while an object is
-- held, so the carry-time fix (B) can be designed from facts: collision settings of the root and of a
-- welded pallet, physics state, and the player's pickup component's properties.
local probedPickup = false
local function collisionInfo(comp)
    if not valid(comp) then return "invalid" end
    local resp = {}
    for ch = 0, 17 do resp[#resp + 1] = tostring(try(function() return comp:GetCollisionResponseToChannel(ch) end, "?")) end
    return string.format("enabled %s profile %s type %s sim %s responses[0-17] %s",
        tostring(try(function() return comp:GetCollisionEnabled() end, "?")),
        tostring(try(function() return comp:GetCollisionProfileName():ToString() end, "?")),
        tostring(try(function() return comp:GetCollisionObjectType() end, "?")),
        tostring(try(function() return comp:IsSimulatingPhysics(NONE) end, "?")),
        table.concat(resp, ""))
end
local function propsOf(obj, filter, label)
    if not valid(obj) then log("PROBE " .. label .. ": none"); return end
    local out = {}
    pcall(function()
        local cls = obj:GetClass()
        while valid(cls) and #out < 80 do
            cls:ForEachProperty(function(prop)
                local n = prop:GetFName():ToString()
                if not filter or n:lower():find(filter) then
                    local v = try(function() return obj[n] end)
                    local s
                    if type(v) == "userdata" then
                        s = try(function() return v:GetFullName() end) or try(function() return v:ToString() end) or "<struct>"
                    else s = tostring(v) end
                    out[#out + 1] = n .. "=" .. tostring(s):sub(1, 90)
                end
            end)
            cls = try(function() return cls:GetSuperStruct() end)
        end
    end)
    log("PROBE " .. label .. " (" .. className(obj) .. "): " .. table.concat(out, "; "))
end
local function probeCarry(rec, held)
    if not cfg.carryProbe then return end
    local pallet = rec.pallets and rec.pallets[1]
    log("PROBE " .. (held and "picked up" or "released") .. " " .. (rec.variant and rec.variant.key or "?")
        .. " at " .. tostring(try(function() local l = rec.actor:K2_GetActorLocation(); return string.format("%.0f,%.0f,%.0f", l.X, l.Y, l.Z) end, "?")))
    log("PROBE   root:   " .. collisionInfo(rec.root))
    log("PROBE   pallet: " .. collisionInfo(pallet))
    if held and not probedPickup then
        probedPickup = true
        propsOf(FindFirstOf("PickupCharacterComponent"), nil, "pickup component")
        propsOf(rec.actor, "pick", "object pickup fields")
        propsOf(rec.actor, "grab", "object grab fields")
    end
    rec.probeTicks = held and 8 or 0
end
local function probeTick(rec)
    if not cfg.carryProbe or (rec.probeTicks or 0) <= 0 then return end
    rec.probeTicks = rec.probeTicks - 1
    log("PROBE   held: loc " .. tostring(try(function() local l = rec.actor:K2_GetActorLocation(); return string.format("%.0f,%.0f,%.0f", l.X, l.Y, l.Z) end, "?"))
        .. " root " .. collisionInfo(rec.root))
end

-- Drop safety (B2, 0.4.0): while carried the game turns all collision off and checks only the crate's
-- own model against walls, so welded pallets can end up inside a wall; when it turns collision back on
-- at release they would be pushed out (stairs stuck at an angle, or flung). So every upper pallet that
-- sits inside something ignores all collision until it is clear again. The test is a box sweep of zero
-- length (as Cleaner Logistics does) over the pallet, shrunk by `clearMargin` so resting contact (floor,
-- a wall it leans on, a box on a step) does not count. Runs while held, while the stairs move, and while
-- any pallet is ignoring.
local kismet, ZERO_COLOR, palletBox
local function overlapsSomething(rec, comp)
    if not valid(kismet) then kismet = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary") end
    if not palletBox then local m = getPalletMesh(); palletBox = m and meshBox(m) end
    if not (valid(kismet) and palletBox) then return false end
    ZERO_COLOR = ZERO_COLOR or { R = 0, G = 0, B = 0, A = 0 }
    local loc = unwrap(comp:K2_GetComponentLocation())
    local rot = unwrap(comp:K2_GetComponentRotation())
    local scl = unwrap(comp:K2_GetComponentScale())
    local b, m = palletBox, cfg.clearMargin or 3
    local c = rotate({ X = (b.min.X + b.max.X) / 2 * scl.X, Y = (b.min.Y + b.max.Y) / 2 * scl.Y,
        Z = (b.min.Z + b.max.Z) / 2 * scl.Z }, rot)
    local centre = { X = loc.X + c.X, Y = loc.Y + c.Y, Z = loc.Z + c.Z }
    local half = {
        X = math.max(1, (b.max.X - b.min.X) / 2 * math.abs(scl.X) - m),
        Y = math.max(1, (b.max.Y - b.min.Y) / 2 * math.abs(scl.Y) - m),
        Z = math.max(1, (b.max.Z - b.min.Z) / 2 * math.abs(scl.Z) - m),
    }
    local orient = { Pitch = rot.Pitch, Yaw = rot.Yaw, Roll = rot.Roll }
    return kismet:BoxTraceSingle(rec.actor, centre, centre, half, orient, 0, false, { rec.actor }, 0, {},
        true, ZERO_COLOR, ZERO_COLOR, 0) == true
end
local function setIgnoring(comp, state, ignore)
    if ignore then
        if not state.saved then
            state.saved = {}
            for ch = 0, 31 do state.saved[ch] = try(function() return comp:GetCollisionResponseToChannel(ch) end, 2) end
        end
        comp:SetCollisionResponseToAllChannels(0)
    elseif state.saved then
        for ch = 0, 31 do local r = state.saved[ch]; comp:SetCollisionResponseToChannel(ch, r) end
    end
end
local function keepClear(rec)
    if cfg.dropSafety == false then return end
    rec.clear = rec.clear or {}
    local held = hasTagNamed(rec.actor, PICKED_UP)
    local loc = try(function() return unwrap(rec.actor:K2_GetActorLocation()) end)
    local moved = loc and (not rec.lastLoc or math.abs(loc.X - rec.lastLoc.X) + math.abs(loc.Y - rec.lastLoc.Y)
        + math.abs(loc.Z - rec.lastLoc.Z) > 0.5)
    if loc then rec.lastLoc = { X = loc.X, Y = loc.Y, Z = loc.Z } end
    if not (held or moved or (rec.ignoring or 0) > 0) then return end
    local n, changed = 0, false
    for i, comp in ipairs(rec.pallets or {}) do
        if valid(comp) then
            local state = rec.clear[i] or {}
            rec.clear[i] = state
            local inside = try(function() return overlapsSomething(rec, comp) end, false) == true
            if inside ~= (state.ignoring or false) then
                pcall(setIgnoring, comp, state, inside)
                state.ignoring, changed = inside, true
            end
            if inside then n = n + 1 end
        end
    end
    rec.ignoring = n
    if changed then log("CLEAR " .. n .. " of " .. #(rec.pallets or {}) .. " upper pallets inside something"
        .. (n > 0 and ", ignoring collision until clear" or "") .. " (held " .. tostring(held) .. ")") end
end

-- Upper pallets solid only while the stairs are frozen (not simulating) and not held, unless welded.
local function updateSolid(rec, force)
    local heldNow = hasTagNamed(rec.actor, PICKED_UP)
    if heldNow ~= rec.wasHeld then
        if rec.wasHeld ~= nil then safely("probe", probeCarry, rec, heldNow) end
        rec.wasHeld = heldNow
    elseif heldNow then safely("probe", probeTick, rec) end
    if rec.welded then safely("clear", keepClear, rec); return end
    tryWeld(rec)
    if rec.welded then rec.solid = true; safely("clear", keepClear, rec); return end
    local simulating = try(function() return rec.root:IsSimulatingPhysics(NONE) end, true) == true
    local held = hasTagNamed(rec.actor, PICKED_UP)
    local solid = (not simulating) and (not held)
    if cfg.frozenCollision == false then solid = false end
    if solid == rec.solid and not force then return end
    rec.solid = solid
    for _, comp in ipairs(rec.pallets or {}) do
        if valid(comp) then pcall(function() comp:SetCollisionEnabled(solid and 3 or 0) end) end
    end
    if not force then
        log("SOLID " .. (solid and "on" or "off") .. " (simulating " .. tostring(simulating) .. ", held " .. tostring(held) .. ")")
    end
end

local function build(rec)
    local actor, root = rec.actor, rec.root
    removeParts(rec)
    local mesh = getPalletMesh()
    local box = mesh and meshBox(mesh)
    if not box then error("no pallet mesh box") end
    local L = layout(box, rec.dir, rec.variant)
    local massBefore = try(function() return root:GetMass() end, "?")
    local profile = try(function() return root:GetCollisionProfileName() end)
    local smc = engineClass("StaticMeshComponent")
    local p = cfg.pallet
    local function palletSetup(comp)
        comp:SetStaticMesh(mesh)
        if profile then pcall(function() comp:SetCollisionProfileName(profile, true) end) end
    end
    rec.pallets = {}
    rec.welded, rec.weldTries, rec.clear, rec.ignoring = false, 0, {}, 0
    for k = 1, L.steps - 1 do
        local pos = { X = 0, Y = 0, Z = k * L.height }
        pos[L.dir.axis] = L.dir.sign * k * L.run
        local comp = addPart(actor, root, smc, palletSetup, pos, { Pitch = 0, Yaw = 0, Roll = 0 }, p, p)
        rec.parts[#rec.parts + 1] = comp
        rec.pallets[#rec.pallets + 1] = comp
    end
    -- flat pallets under the back (7-step stairs): stacked under the top step, same footprint
    for j = 0, L.base - 1 do
        local pos = { X = 0, Y = 0, Z = j * L.height }
        pos[L.dir.axis] = L.dir.sign * L.top * L.run
        local comp = addPart(actor, root, smc, palletSetup, pos, { Pitch = 0, Yaw = 0, Roll = 0 }, p, p)
        rec.parts[#rec.parts + 1] = comp
        rec.pallets[#rec.pallets + 1] = comp
    end
    local sup = addPart(actor, root, smc, palletSetup, L.supportPos, L.supportRot, L.supportScale, p)
    rec.parts[#rec.parts + 1] = sup
    rec.pallets[#rec.pallets + 1] = sup
    updateSolid(rec, true)
    if rec.ramp then
        local channel = playerChannel()
        rec.parts[#rec.parts + 1] = addPart(actor, root, engineClass("BoxComponent"), function(rb)
            rb:SetBoxExtent(L.rampExtent, true)
            rb:SetCollisionEnabled(3)                    -- query and physics
            rb:SetCollisionResponseToAllChannels(0)      -- ignore everything
            rb:SetCollisionResponseToChannel(channel, 2) -- block the player
            pcall(function() rb:SetHiddenInGame(not cfg.showRamp, false) end)
        end, L.rampPos, L.rampRot, ONE, p)
    end
    local msg = string.format("BUILD (%s) %s: %d steps, %d flat under the back (support/step %.2f), step %.1f cm up and %.1f cm forward, slope %.1f deg, "
        .. "step %.1f x %.1f cm, support gap %.1f cm, direction %s%s, ramp %s%s",
        rec.why or "?", rec.variant and rec.variant.key or "?", L.steps, L.base, L.ratio, L.height, L.run, L.slope, L.length, L.width, L.gap, (L.dir.sign > 0 and "+" or "-"), L.dir.axis,
        rec.ramp and "on" or "off", L.overlap and "; WARNING the support cuts into the step below the top" or "")
    local msg2 = "  mass " .. fmt(massBefore) .. " -> " .. fmt(try(function() return root:GetMass() end, "?"))
        .. ", simulating " .. tostring(try(function() return root:IsSimulatingPhysics(NONE) end, "?"))
        .. ", parts " .. #rec.parts .. ", upper pallets solid " .. tostring(rec.solid) .. ", welded " .. tostring(rec.welded)
    if rec.quiet then if cfg.verbose then log(msg); log(msg2) end else log(msg); log(msg2) end
end

local function makeStairs(actor, why, variant)
    local root = try(function() return actor.RootComponent end)
    if not valid(root) or not className(root):find("StaticMeshComponent") then
        log("BUILD the object's root is " .. (valid(root) and className(root) or "missing") .. ", not a mesh; pick another object")
        return
    end
    local mesh = getPalletMesh()
    if not mesh then return end
    local rec = {
        actor = actor, root = root, parts = {}, dir = dirIndex(), ramp = cfg.ramp ~= false,
        orig = {
            mesh = try(function() return root.StaticMesh end),
            scale = try(function() return actor:GetActorScale3D() end),
            initial = try(function() return actor.InitialScale end),
        },
    }
    rec.why = why
    rec.variant = variant or VARIANTS[1]
    root:SetStaticMesh(mesh)
    actor:SetActorScale3D(cfg.pallet)
    pcall(function() actor.InitialScale = cfg.pallet end)
    stairs[actor:GetAddress()] = rec
    build(rec)
    rec.why = nil
end

-- Back to a plain crate at full size (scale 1, whatever the save held).
local function unmakeStairs(rec)
    removeParts(rec)
    local o = rec.orig
    if valid(o.mesh) then rec.root:SetStaticMesh(o.mesh) end
    rec.actor:SetActorScale3D(ONE)
    pcall(function() rec.actor.InitialScale = ONE end)
    stairs[rec.actor:GetAddress()] = nil
    log("BUILD turned back into " .. className(rec.actor))
end

-- ---------------------------------------------------------------- what the player looks at
local function lookedAt()
    local pc = H.GetPlayerController()
    if not valid(pc) then return nil end
    local pawn, cam = pc.Pawn, pc.PlayerCameraManager
    if not valid(pawn) or not valid(cam) then return nil end
    local kml, ksl = H.GetKismetMathLibrary(), H.GetKismetSystemLibrary()
    local start = cam:GetCameraLocation()
    local stop = kml:Add_VectorVector(start, kml:Multiply_VectorFloat(kml:GetForwardVector(cam:GetCameraRotation()), 400.0))
    local hit, color = {}, { R = 0, G = 0, B = 0, A = 0 }
    local ok, wasHit = pcall(function()
        return ksl:SphereTraceSingle(pawn, start, stop, 4.0, 0, false, {}, 0, hit, true, color, color, 0.0)
    end)
    if not ok or not wasHit then return nil end
    local okA, actor = pcall(function() return hit.HitObjectHandle.ReferenceObject:Get() end)
    actor = okA and unwrap(actor) or nil
    if valid(actor) and className(actor):find("Component") then
        actor = try(function() return actor:GetOwner() end)
    end
    if valid(actor) then return actor end
end

-- ---------------------------------------------------------------- test keys
local function inspect()
    local pc = H.GetPlayerController()
    local pawn = valid(pc) and pc.Pawn or nil
    if valid(pawn) then
        local cm = try(function() return pawn.CharacterMovement end)
        log("PLAYER " .. className(pawn) .. ": step height " .. fmt(try(function() return cm.MaxStepHeight end, "?"))
            .. " cm, steepest walkable slope " .. fmt(try(function() return cm:GetWalkableFloorAngle() end, "?"))
            .. " deg, capsule radius " .. fmt(try(function() return pawn.CapsuleComponent:GetScaledCapsuleRadius() end, "?"))
            .. ", half height " .. fmt(try(function() return pawn.CapsuleComponent:GetScaledCapsuleHalfHeight() end, "?"))
            .. ", collision channel " .. tostring(playerChannel()))
    end
    local mesh = getPalletMesh()
    local box = mesh and meshBox(mesh)
    if box then
        log("PALLET mesh box " .. vec(box.min) .. " to " .. vec(box.max) .. " (size "
            .. fmt(box.max.X - box.min.X) .. " x " .. fmt(box.max.Y - box.min.Y) .. " x " .. fmt(box.max.Z - box.min.Z) .. " cm)")
        for i = 1, 2 do
            local L = layout(box, i)
            log(string.format("  climbing along %s: %d steps (support/step %.2f), %.1f cm up and %.1f cm forward, slope %.1f deg%s",
                L.dir.axis, L.steps, L.ratio, L.height, L.run, L.slope, L.overlap and ", support cuts into the step below the top" or ""))
        end
    end
    local actor = lookedAt()
    if not actor then log("INSPECT nothing in view"); return end
    log("INSPECT " .. try(function() return actor:GetFullName() end, "?"))
    local root = try(function() return actor.RootComponent end)
    if valid(root) then
        log("  root " .. objName(root) .. " (" .. className(root) .. "), mesh "
            .. (valid(try(function() return root.StaticMesh end)) and objName(root.StaticMesh) or "none")
            .. ", simulating " .. tostring(try(function() return root:IsSimulatingPhysics(NONE) end, "?"))
            .. ", mass " .. fmt(try(function() return root:GetMass() end, "?"))
            .. ", profile " .. tostring(try(function() return root:GetCollisionProfileName():ToString() end, "?")))
    end
    log("  scale " .. vec(try(function() return actor:GetActorScale3D() end)) .. ", InitialScale "
        .. vec(try(function() return actor.InitialScale end)) .. ", container "
        .. tostring(valid(try(function() return actor.ContainerComponent end))))
    local comps = try(function() return actor:K2_GetComponentsByClass(engineClass("ActorComponent")) end)
    if comps then
        local names = {}
        for i = 1, count(comps) do
            local c = unwrap(comps[i])
            if valid(c) then names[#names + 1] = objName(c) .. ":" .. className(c) end
        end
        log("  " .. #names .. " components: " .. table.concat(names, ", "))
    end
    local rec = stairs[actor:GetAddress()]
    if rec then log("  stairs: " .. #rec.parts .. " parts, direction " .. rec.dir .. ", ramp " .. tostring(rec.ramp)) end
end


-- ---------------------------------------------------------------- tags
local function holderOf(actor)
    local ok, h = pcall(function() return actor.GameplayTags end)
    if ok and valid(h) then return unwrap(h) end
end
local function hasTagName(actor, name)
    local h = holderOf(actor)
    if not h then return false end
    local ok, res = pcall(function() return h:HasTag(tagStruct(name), true) end)
    return ok and unwrap(res) == true
end
-- Which stairs a crate is, from its tag (nil: an ordinary crate).
local function variantOf(actor)
    for i = #VARIANTS, 1, -1 do
        if hasTagName(actor, VARIANTS[i].tag) then return VARIANTS[i] end
    end
end
-- Tag the crate as the given stairs (nil: remove every stairs tag).
local function setTag(actor, variant)
    local h = holderOf(actor)
    if not h then return false end
    for _, v in ipairs(VARIANTS) do
        if v ~= variant then pcall(function() h:RemoveTag(tagStruct(v.tag), true, true) end) end
    end
    if variant then return pcall(function() h:AddTag(tagStruct(variant.tag), true) end) end
    return true
end
local function tagRegistered()
    local lib = StaticFindObject("/Script/GameplayTags.Default__BlueprintGameplayTagLibrary")
    if not valid(lib) then return false end
    for _, v in ipairs(VARIANTS) do
        local ok, res = pcall(function() return lib:MatchesTag(tagStruct(v.tag), tagStruct(v.tag), false) end)
        if not (ok and res == true) then return false, v.tag end
    end
    return true
end

-- ---------------------------------------------------------------- finding stairs
-- Stairs are crates with the tag. BP_Crate has no Initialize or BeginPlay of its own (read from the
-- game files 2026-12-16), so MiniPallet's early hook on the Blueprint is not available. This build
-- tries the points that exist and counts each, so the log shows which ones see crates from the save:
-- the native InteractiveObject Initialize, and right after the save system loads. Scans after a crate
-- appears, after load and every 30 s are the fallback.
local stats = { early = {}, late = 0, scans = 0 }
local function consider(actor, where)
    if not valid(actor) or stairs[actor:GetAddress()] then return false end
    if className(actor) ~= CRATE_CLASS then return false end
    local v = variantOf(actor)
    if not v then return false end
    stats.early[where] = (stats.early[where] or 0) + 1
    makeStairs(actor, where, v)
    return true
end
local function scan(reason)
    stats.scans = stats.scans + 1
    local n, built = 0, 0
    for _, crate in ipairs(FindAllOf(CRATE_CLASS) or {}) do
        if valid(crate) and not objName(crate):find("^Default__") then
            n = n + 1
            if consider(crate, "scan") then built = built + 1 end
        end
    end
    local known = 0
    for _ in pairs(stairs) do known = known + 1 end
    if built > 0 or reason ~= "timer" then
        local parts = {}
        for k, v in pairs(stats.early) do parts[#parts + 1] = k .. " " .. v end
        log("SCAN (" .. reason .. ") " .. n .. " crate(s), " .. known .. " stairs, built now " .. built
            .. "; built so far by " .. (#parts > 0 and table.concat(parts, ", ") or "nothing"))
    end
end

-- ---------------------------------------------------------------- Market item
local function parseGuid(s)
    local h = tostring(s):gsub("[{}%-]", "")
    if #h ~= 32 or h:find("[^%x]") then return nil end
    return {
        A = tonumber(h:sub(1, 8), 16), B = tonumber(h:sub(9, 16), 16),
        C = tonumber(h:sub(17, 24), 16), D = tonumber(h:sub(25, 32), 16),
    }
end
local function sameGuid(a, b)
    local ok, res = pcall(function() return a.A == b.A and a.B == b.B and a.C == b.C and a.D == b.D end)
    return ok and res
end
local function productClassPath(product)
    local k = H.GetKismetSystemLibrary()
    local ok, s = pcall(function() return k:Conv_SoftClassReferenceToString(product.objectClass):ToString() end)
    if ok then return tostring(s) end
end
local function makeTag(name)
    local okU, pu = pcall(function() return StaticFindObject("/Script/CashCleanerSim.ProjectUtils"):GetCDO() end)
    if okU and valid(pu) then
        local ok, t = pcall(function() return pu:StringToGameplayTag(name) end)
        if ok and t ~= nil then return t end
    end
    return tagStruct(name)
end

-- The Market picture comes from our own cooked data asset (Tools/BuildMarket.sh): a one-product
-- copy of the crate's Market entry whose CustomIcon already points at our cooked texture. The script
-- copies that whole product into the Market, the way NewCurrencyCore adds its compendiums. Setting
-- CustomIcon from Lua instead crashed UE4SS 3.0.1 (0.1.6).
local function ownProduct(asset)
    local K = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    if not valid(K) then return end
    local ok, own = pcall(function()
        return K:LoadAsset_Blocking(K:Conv_SoftObjPathToSoftObjRef(K:MakeSoftObjectPath(asset)))
    end)
    if not ok or not valid(own) then log("WARNING market asset not found (PalletStairs_Market_P not installed?): " .. tostring(own)); return end
    if count(own.Products) ~= 1 then log("WARNING market asset has " .. count(own.Products) .. " products"); return end
    return own.Products[1]
end

local injected = false
-- Shift+F7: write the Market's view of our product next to the crate's, field by field.
local function tagsOf(container)
    local out = {}
    pcall(function()
        local arr = container.GameplayTags
        for i = 1, count(arr) do out[#out + 1] = tostring(arr[i].TagName:ToString()) end
    end)
    return table.concat(out, ",")
end
local function describeProduct(label, p, i)
    local f = function(name) return tostring(try(function() return p[name] end, "?")) end
    local g = try(function() local x = p.ProductId; return string.format("%08X-%08X-%08X-%08X", x.A, x.B, x.C, x.D) end, "?")
    log(string.format("MARKET %s #%d id %s type %s class %s cat [%s] tags [%s] price %s stockSet %s stock %s refresh %s/%s delivery %s limitSet %s limit %s rep %s dlc %s icon %s name %s desc %s",
        label, i, g, f("ProductType"), tostring(productClassPath(p)), tagsOf(try(function() return p.MarketCategories end)),
        tagsOf(try(function() return p.ObjectTags end)), f("Price"), f("bStockCapacitySet"), f("StockCapacity"),
        f("RefreshmentDuration"), f("RefreshmentCount"), f("DeliveryDuration"), f("bPossessionLimitSet"), f("PossessionLimit"),
        f("ReputationRequirement"), tostring(try(function() return p.IncludedInDLC.TagName:ToString() end, "?")),
        f("bCustomIconSet"), f("bCustomNameSet"), f("bCustomDescriptionSet")))
end
local shopIndex
local function addProduct(ms, v, crate)
    local products = ms.MarketData.Products
    local id = parseGuid(v.productId)
    if not id then log("WARNING bad product id for " .. v.key .. " in config.lua; no shop item"); return true end
    for i = 1, count(products) do
        if sameGuid(products[i].ProductId, id) then log("SHOP " .. v.key .. " already present"); return true end
    end
    local own = ownProduct(v.asset)
    local donor = own or crate
    local index = count(products) + 1
    products[index] = donor
    if count(products) < index then log("WARNING could not add the " .. v.key .. " shop item"); return false end
    local item = products[index]
    item.ProductId = id
    if v.key == "short" then shopIndex = index end
    local price = tonumber(v.price) or math.floor((tonumber(crate.Price) or 0) * (v.priceFactor or 1.0) + 0.5)
    item.Price = price
    -- Name and description come cooked in our Market asset. Only the fallback (crate copy, no asset)
    -- gets a name from here; setting CustomDescription from Lua made the product vanish (0.1.6-0.1.11).
    if not own then
        item.CustomName = FText(v.name)
        item.bCustomNameSet = true
    end
    -- add the stairs tag to the delivered object's tags (the crate's own tags stay)
    local tags = item.ObjectTags.GameplayTags
    tags[count(tags) + 1] = makeTag(v.tag)
    pcall(function() ms:Restock(item.ProductId, true, true) end)
    log("SHOP added \"" .. v.name .. "\" at " .. price .. " (crate " .. tostring(crate.Price) .. "), picture " .. (own and "ours" or "the crate's"))
    return true
end
local function addShopItem()
    if injected or not cfg.shopItem then return end
    local ms = FindFirstOf("MarketSubsystem")
    if not valid(ms) then log("WARNING no MarketSubsystem; no shop item"); return end
    local products = ms.MarketData.Products
    local crate
    for i = 1, count(products) do
        if productClassPath(products[i]) == CRATE then crate = products[i]; break end
    end
    if not crate then log("WARNING the Market has no crate to copy; no shop item"); return end
    for _, v in ipairs(VARIANTS) do
        if not v.off then safely("shop " .. v.key, addProduct, ms, v, crate) end
    end
    pcall(function() ms:OnStockChanged() end)
    injected = true
end

local function marketDump()
    local ms = FindFirstOf("MarketSubsystem")
    if not valid(ms) then log("MARKET no MarketSubsystem"); return end
    local products = ms.MarketData.Products
    local id = parseGuid(cfg.productId)
    log("MARKET " .. count(products) .. " products in " .. tostring(try(function() return ms.MarketData:GetFullName() end, "?")))
    for i = 1, count(products) do
        local p = products[i]
        if sameGuid(p.ProductId, id) then describeProduct("ours", p, i)
        elseif productClassPath(p) == CRATE then describeProduct("crate-based", p, i) end
    end
    if shopIndex then
        log("MARKET entry " .. shopIndex .. " (where we added at load): class " .. tostring(productClassPath(products[shopIndex])))
        describeProduct("at-our-index", products[shopIndex], shopIndex)
    end
    for _, fn in ipairs({ "IsProductKnown" }) do
        local ok, r = pcall(function() return ms[fn](ms, id) end)
        log("MARKET " .. fn .. "(ours): " .. tostring(ok) .. " " .. tostring(ok and unwrap(r) or r))
    end
end

-- ---------------------------------------------------------------- test keys
-- Shift+F9 on a crate: tag it as stairs (kept through saves, like a bought one), or untag it.
local function buildKey()
    local actor = lookedAt()
    if not actor then log("BUILD nothing in view"); return end
    local rec = stairs[actor:GetAddress()]
    if className(actor) ~= CRATE_CLASS then log("BUILD this is a " .. className(actor) .. ", not a crate"); return end
    -- each press: crate -> 4-step stairs -> 7-step stairs -> crate
    local nextV
    if not rec then nextV = VARIANTS[1]
    elseif rec.variant == VARIANTS[1] then nextV = VARIANTS[2] end
    if rec then unmakeStairs(rec) end
    if not setTag(actor, nextV) then log("BUILD could not tag the crate"); return end
    if nextV then makeStairs(actor, "key", nextV) end
end

local function rampKey()
    local actor = lookedAt()
    local rec = actor and stairs[actor:GetAddress()]
    if not rec then log("RAMP no stairs in view"); return end
    rec.ramp = not rec.ramp
    build(rec)
end

local function turnKey()
    local actor = lookedAt()
    local rec = actor and stairs[actor:GetAddress()]
    if not rec then log("TURN no stairs in view"); return end
    rec.dir = rec.dir % 4 + 1
    build(rec)
end

local pending
local function bind(keyName, fn, label)
    if not keyName then return end
    local key = Key[keyName]
    if not key then log("WARNING unknown key " .. tostring(keyName)); return end
    local mods = {}
    for name in tostring(cfg.modifiers or "SHIFT"):gmatch("[A-Z]+") do
        if ModifierKey[name] then mods[#mods + 1] = ModifierKey[name] end
    end
    RegisterKeyBind(key, mods, function() pending = { fn, label } end)
end
bind(cfg.inspectKey, inspect, "inspect")
bind(cfg.marketKey, marketDump, "market")
bind(cfg.buildKey, buildKey, "build")
bind(cfg.rampKey, rampKey, "ramp")
bind(cfg.turnKey, turnKey, "turn")

-- ---------------------------------------------------------------- install
-- Classes loaded with LoadClassAsset_Blocking: StaticFindObject of a class that is not loaded yet
-- can crash UE4SS 3.0.1 in big saves (found by CCSPerfFix).
local function loadClass(path)
    local k = H.GetKismetSystemLibrary()
    local ok, cls = pcall(function()
        return k:LoadClassAsset_Blocking(k:Conv_SoftClassPathToSoftClassRef(k:MakeSoftClassPath(path)))
    end)
    if ok and valid(cls) then return cls end
end

local newCrates = 0
local rescanAt = {}
local clock = 0
local nextTimer = 30
local installed, idle = false, false

local function hook(where, fn, post)
    local okH, errH
    if post then
        okH, errH = pcall(RegisterHook, fn, function() end, post)
    else
        okH, errH = pcall(RegisterHook, fn, function(ctx) safely(where, consider, unwrap(ctx), where) end)
    end
    log(okH and ("HOOK " .. where .. " " .. fn) or ("WARNING hook " .. fn .. " failed: " .. tostring(errH)))
end

local function install()
    local tagsOk, missingTag = tagRegistered()
    if not tagsOk then
        log("ERROR tag " .. tostring(missingTag) .. " not registered: is the current PalletStairs_P.pak in Content/Paks/~mods? Mod idle.")
        idle = true
        return
    end
    if not loadClass(CRATE) then log("ERROR BP_Crate not found; mod idle"); idle = true; return end
    NotifyOnNewObject(CRATE, function() newCrates = newCrates + 1 end)
    hook("native-init", "/Script/CashCleanerSim.InteractiveObject:Initialize")
    hook("save-load", "/Script/CashCleanerSim.SaveSubsystem:Load", function() safely("scan", scan, "after save load") end)
    -- The Market is rebuilt per world: add the item when the smartphone subsystem starts (as
    -- bm_more_containers does) and forget it when the world goes away. This world's is up already.
    if loadClass(SMARTPHONE) then
        pcall(RegisterHook, SMARTPHONE .. ":ExecuteInitialization", function()
            if not idle then safely("shop", addShopItem) end
        end)
        pcall(RegisterHook, SMARTPHONE .. ":DeinitializeBP", function()
            injected = false
            stairs = {}
        end)
    end
    safely("shop", addShopItem)
    scan("load")
    rescanAt[#rescanAt + 1] = clock + 5
    rescanAt[#rescanAt + 1] = clock + 15
end

LoopInGameThreadWithDelay(250, function()
    clock = clock + 0.25
    if pending then
        local job = pending
        pending = nil
        safely(job[2], job[1])
    end
    if not installed then
        local pc = H.GetPlayerController()
        if not valid(pc) or not valid(pc.Pawn) then return end
        installed = true
        safely("install", install)
        return
    end
    if idle then return end
    for key, rec in pairs(stairs) do
        if not valid(rec.actor) then stairs[key] = nil else safely("solid", updateSolid, rec) end
    end
    if newCrates > 0 then
        newCrates = 0
        -- the tag arrives during initialization: look now and again a little later
        rescanAt[#rescanAt + 1] = clock + 0.25
        rescanAt[#rescanAt + 1] = clock + 2
    end
    local due = false
    for i = #rescanAt, 1, -1 do
        if clock >= rescanAt[i] then due = true; table.remove(rescanAt, i) end
    end
    if due then safely("scan", scan, "new crate")
    elseif clock >= nextTimer then
        nextTimer = clock + 30
        safely("scan", scan, "timer")
    end
end)

log("Loaded " .. MOD .. " " .. VERSION .. ": pallet " .. vec(cfg.pallet) .. ", shift " .. fmt(cfg.shift)
    .. ", support " .. vec(cfg.support))
