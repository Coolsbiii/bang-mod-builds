-- Bang-Mod summon: calls a ped over to the player through VISE's tracked spawn
-- (VISE::_CREATE_PED_TRACKED -> VISE::_CREATE_RESULT -> VISE::_CREATE_RELEASE,
-- the same pair scripts/lib/vise_helpers.luau wraps).
--
-- The models are real 1.0.2.1 ped catalog entries with their precomputed
-- MurmurHash3-x64 model hashes, so the game is asked for an exact model name
-- that exists; the nudist and swim models are in the game's own catalog.

local Core = require("@/core")

local Summon = {}

Summon.MODELS = {
    { model = "a_f_y_aa_nudist_nude_mixed_mid_00", hash = "0x0C336006DF2628F4", label = "Nudist" },
    { model = "a_f_y_aa_nudisthippie_nude_mixed_mid_00", hash = "0x34F5B06DCD0200DC", label = "Nudist Hippie" },
    { model = "a_f_y_aa_nudistswingersexy_nude_mixed_mid_00", hash = "0x72E5748E3C59FCC6", label = "Nudist Swinger" },
    { model = "a_f_m_aa_nudist_nude_mixed_mid_00", hash = "0x710955AFAA454943", label = "Nudist Milf" },
    { model = "a_f_y_aa_localbeachpop_sexy_mixed_mid_00", hash = "0xCC485E52964117DD", label = "Beach Babe" },
    { model = "a_f_y_aa_sugarbaby_swim_mixed_high_00", hash = "0x8818463C6FCC6F56", label = "Sugar Baby" },
    { model = "a_f_y_aa_touristglamtwerk_sexy_mixed_mid_00", hash = "0x8B01C97D337A33A0", label = "Twerk Tourist" },
    { model = "s_f_y_aa_bikinicarwash_00", hash = "0x08B0754C4C4B1345", label = "Bikini Car Wash" },
    { model = "s_f_y_aa_dancernine1nine_00", hash = "0xFCEB0D55B80DCC92", label = "Dancer" },
    { model = "s_f_y_ff_starlet_00", hash = "0x654F7D384F18F08B", label = "Starlet" },
}

-- VISE::_CREATE_RESULT states (vise_helpers.luau TrackedSpawnState).
local STATE_READY = 2
local STATE_FAILED = 3
local SPAWN_TIMEOUT_S = 10.0
local SPAWN_DISTANCE_M = 2.4

local state = {
    index = 0,
    req = 0,
    elapsed = 0.0,
    pending_label = nil,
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
    return state.req ~= 0
end

function Summon.clear()
    if state.req ~= 0 then
        Core.call("VISE::_CREATE_RELEASE", "u32->b", state.req)
        state.req = 0
    end
    delete_ped(state.current)
    state.current = nil
    state.pending_label = nil
end

-- Starts a tracked spawn of the next model in the list, in front of the player.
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

    if state.req ~= 0 then
        Core.call("VISE::_CREATE_RELEASE", "u32->b", state.req)
        state.req = 0
    end
    delete_ped(state.current)
    state.current = nil

    local tx, ty = Core.offset_in_front(px, py, ph, SPAWN_DISTANCE_M, 0.0)
    local ok_c, req = Core.call("VISE::_CREATE_PED_TRACKED", "u64,v3,f32->u32", hash, tx, ty, pz, ph + math.pi)
    if not ok_c or type(req) ~= "number" or req == 0 then
        return false, "spawn_refused"
    end
    state.index = idx
    state.req = req
    state.elapsed = 0.0
    state.pending_label = entry.label
    return true, entry.label
end

-- Polls the pending spawn once per tick. Returns (handle, label) on the tick
-- the ped arrives, otherwise nil. A spawn that fails or times out is released.
function Summon.tick(dt)
    if state.req == 0 then
        return nil
    end
    state.elapsed = state.elapsed + dt
    local ok, got_state, handle = Core.call("VISE::_CREATE_RESULT", "u32->i32,h", state.req)
    if not ok or type(got_state) ~= "number" then
        return nil
    end
    if got_state == STATE_READY and Core.valid_handle(handle) then
        Core.call("VISE::_CREATE_RELEASE", "u32->b", state.req)
        state.req = 0
        state.current = handle
        local label = state.pending_label
        state.pending_label = nil
        return handle, label
    end
    if got_state == STATE_FAILED or state.elapsed >= SPAWN_TIMEOUT_S then
        Core.call("VISE::_CREATE_RELEASE", "u32->b", state.req)
        state.req = 0
        state.pending_label = nil
    end
    return nil
end

return Summon
