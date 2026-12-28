-- Bang-Mod summon: calls a ped over to the player with VISE's own spawn
-- builtins: VISE::_CREATE_PED queues the model, then VISE::_POOL_FIND_NEAREST
-- looks at the spawn spot until the ped exists (the signatures are the ones
-- sdk/include/vise_builtins.hpp uses: create_ped(u64, vec3, f32) -> i32 queued;
-- find_nearest(kind, x, y, z, radius, exclude) -> 16-byte handle).
--
-- The models are real 1.0.2.1 ped catalog entries with their precomputed
-- MurmurHash3-x64 model hashes, so the game is asked for an exact model name
-- that exists; the nudist and swim models are in the game's own catalog.

local Core = require("@/core")

local Summon = {}

Summon.MODELS = {
    { model = "a_f_y_aa_nudist_nude_mixed_mid_00", hash = "0x0C336006DF2628F4", label = "Nudist" }, -- vise-validate: model-hash
    { model = "a_f_y_aa_nudisthippie_nude_mixed_mid_00", hash = "0x34F5B06DCD0200DC", label = "Nudist Hippie" }, -- vise-validate: model-hash
    { model = "a_f_y_aa_nudistswingersexy_nude_mixed_mid_00", hash = "0x72E5748E3C59FCC6", label = "Nudist Swinger" }, -- vise-validate: model-hash
    { model = "a_f_m_aa_nudist_nude_mixed_mid_00", hash = "0x710955AFAA454943", label = "Nudist Milf" }, -- vise-validate: model-hash
    { model = "a_f_y_aa_localbeachpop_sexy_mixed_mid_00", hash = "0xCC485E52964117DD", label = "Beach Babe" }, -- vise-validate: model-hash
    { model = "a_f_y_aa_sugarbaby_swim_mixed_high_00", hash = "0x8818463C6FCC6F56", label = "Sugar Baby" }, -- vise-validate: model-hash
    { model = "a_f_y_aa_touristglamtwerk_sexy_mixed_mid_00", hash = "0x8B01C97D337A33A0", label = "Twerk Tourist" }, -- vise-validate: model-hash
    { model = "s_f_y_aa_bikinicarwash_00", hash = "0x08B0754C4C4B1345", label = "Bikini Car Wash" }, -- vise-validate: model-hash
    { model = "s_f_y_aa_dancernine1nine_00", hash = "0xFCEB0D55B80DCC92", label = "Dancer" }, -- vise-validate: model-hash
    { model = "s_f_y_ff_starlet_00", hash = "0x654F7D384F18F08B", label = "Starlet" }, -- vise-validate: model-hash
}

-- VISE builtin kind for pools: ped = 0 (vise::pools::Kind in vise_builtins.hpp).
local POOL_KIND_PED = 0
local FIND_INTERVAL_S = 0.15
local FIND_RADIUS_M = 1.5
local SPAWN_TIMEOUT_S = 10.0
local SPAWN_DISTANCE_M = 2.4
local ZERO_HANDLE = string.rep("\0", 16)

local state = {
    index = 0,
    pending = false,
    elapsed = 0.0,
    find_in = 0.0,
    spot = nil, -- { x, y, z } of the queued spawn
    pending_label = nil,
    player = nil,
    current = nil,
}

local function delete_ped(handle)
    if handle ~= nil and Core.exists(handle) then
        Core.call("ENTITY::DELETE_ENTITY", "buf->", buffer.fromstring(handle))
    end
end

function Summon.count()
    return #Summon.MODELS
end

function Summon.index()
    return state.index
end

-- The ped this script called over, if it is still alive.
function Summon.current()
    if state.current ~= nil and Core.exists(state.current) then
        return state.current
    end
    return nil
end

function Summon.pending()
    return state.pending
end

function Summon.clear()
    state.pending = false
    state.spot = nil
    state.pending_label = nil
    delete_ped(state.current)
    state.current = nil
end

-- Queues the next model in the list in front of the player.
-- Returns (true, label) or (false, reason).
function Summon.summon(player)
    if player == nil then
        return false, "player"
    end
    local ok, px, py, pz = Core.coords(player)
    if not ok then
        return false, "coords"
    end
    local ok_h, ph = Core.heading(player)
    if not ok_h then
        ph = 0.0
    end
    local n = #Summon.MODELS
    if n == 0 then
        return false, "no_models"
    end
    local idx = (state.index % n) + 1
    local entry = Summon.MODELS[idx]
    local hash = entry.hash
    if hash == nil then
        hash = vise.mm3_64(entry.model)
    end

    delete_ped(state.current)
    state.current = nil

    local tx, ty = Core.offset_in_front(px, py, ph, SPAWN_DISTANCE_M, 0.0)
    local ok_c, queued = Core.call("VISE::_CREATE_PED", "u64,v3,f32->i32", hash, tx, ty, pz, ph + math.pi)
    if not ok_c or queued ~= 1 then
        return false, "spawn_refused"
    end
    state.index = idx
    state.pending = true
    state.elapsed = 0.0
    state.find_in = 0.0
    state.spot = { x = tx, y = ty, z = pz }
    state.pending_label = entry.label
    state.player = player
    return true, entry.label
end

-- Looks for the queued ped every FIND_INTERVAL_S seconds. Returns (handle,
-- label) on the tick it appears, otherwise nil. Gives up after the timeout.
function Summon.tick(dt)
    if not state.pending then
        return nil
    end
    state.elapsed = state.elapsed + dt
    if state.elapsed >= SPAWN_TIMEOUT_S then
        state.pending = false
        state.spot = nil
        state.pending_label = nil
        return nil
    end
    state.find_in = state.find_in - dt
    if state.find_in > 0.0 then
        return nil
    end
    state.find_in = FIND_INTERVAL_S

    local spot = state.spot
    if spot == nil then
        state.pending = false
        return nil
    end
    local exclude = state.player
    if exclude == nil then
        exclude = ZERO_HANDLE
    end
    local ok, handle = Core.call(
        "VISE::_POOL_FIND_NEAREST",
        "i32,f32,f32,f32,f32,h->h",
        POOL_KIND_PED,
        spot.x,
        spot.y,
        spot.z,
        FIND_RADIUS_M,
        exclude
    )
    if not ok then
        -- A VISE build without the pool builtin: stop asking, keep playing.
        state.pending = false
        state.spot = nil
        state.pending_label = nil
        return nil
    end
    if Core.valid_handle(handle) and handle ~= state.player and Core.exists(handle) then
        state.pending = false
        state.spot = nil
        state.current = handle
        local label = state.pending_label
        state.pending_label = nil
        return handle, label
    end
    return nil
end

return Summon
