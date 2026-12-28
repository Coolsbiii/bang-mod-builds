-- Bang-Mod core: safe native wrappers, placement math, ped helpers.
-- Natives are only ever called from vise.on_tick (VISE contract); every call
-- is wrapped in pcall so a missing native or a changed signature never stops
-- the tick handler.

local Core = {}

Core.LOG_PREFIX = "bang_mod: "
Core.RAD = math.pi / 180.0

function Core.log(msg)
    vise.log(Core.LOG_PREFIX .. tostring(msg))
end

function Core.natives()
    return vise.native ~= nil and vise.native.available() == true
end

-- Returns true plus the native's return values, or false when the call raised.
function Core.call(name, sig, ...)
    if not Core.natives() then
        return false
    end
    local ok, a, b, c, d = pcall(vise.native.call, name, sig, ...)
    if not ok then
        return false
    end
    return true, a, b, c, d
end

function Core.clamp(v, lo, hi)
    if type(v) ~= "number" or v ~= v then
        return lo
    end
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

-- dt is clamped so a frame spike cannot blow up the jiggle spring.
function Core.safe_dt(dt)
    if type(dt) ~= "number" or dt ~= dt then
        return 1.0 / 60.0
    end
    return Core.clamp(dt, 0.001, 0.1)
end

-- GTA heading: 0 faces +Y, pi/2 faces -X (same convention VISE documents for
-- its audio listener and the runtime's heading natives).
function Core.offset_in_front(x, y, heading_rad, forward_m, right_m)
    local fx = -math.sin(heading_rad)
    local fy = math.cos(heading_rad)
    local rx = fy
    local ry = -fx
    local side = right_m or 0.0
    return x + fx * forward_m + rx * side, y + fy * forward_m + ry * side
end

function Core.distance(ax, ay, az, bx, by, bz)
    local dx = ax - bx
    local dy = ay - by
    local dz = az - bz
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- VISE's handle_valid is exactly "16-byte raw string with at least one non-zero
-- byte"; checking it here keeps one definition for every caller and works in
-- offline test hosts too.
function Core.valid_handle(handle)
    if type(handle) ~= "string" or #handle ~= 16 then
        return false
    end
    for i = 1, 16 do
        if string.byte(handle, i) ~= 0 then
            return true
        end
    end
    return false
end

function Core.player_ped()
    if not Core.natives() then
        return nil
    end
    local ok, ped = Core.call("PLAYER::PLAYER_PED_ID", "->h")
    if not ok or not Core.valid_handle(ped) then
        return nil
    end
    return ped
end

function Core.exists(handle)
    if not Core.valid_handle(handle) then
        return false
    end
    local ok, e = Core.call("ENTITY::DOES_ENTITY_EXIST", "h->b", handle)
    return ok and e == true
end

function Core.coords(entity)
    local ok, x, y, z = Core.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", entity, true)
    if not ok then
        return false, 0.0, 0.0, 0.0
    end
    return true, x, y, z
end

function Core.heading(entity)
    local ok, h = Core.call("ENTITY::GET_ENTITY_HEADING", "h->f32", entity)
    if not ok then
        return false, 0.0
    end
    return true, h
end

function Core.velocity(entity)
    local ok, vx, vy, vz = Core.call("ENTITY::GET_ENTITY_VELOCITY", "h->v3", entity)
    if not ok then
        return 0.0, 0.0, 0.0
    end
    return vx, vy, vz
end

function Core.teleport(entity, x, y, z, heading)
    if entity == nil then
        return false
    end
    Core.call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", x, y, z)
    local ok = Core.call(
        "ENTITY::SET_ENTITY_COORDS_NO_OFFSET",
        "h,v3,b,b,b,f32->",
        entity,
        x,
        y,
        z,
        false,
        false,
        false,
        0.0
    )
    if ok and heading ~= nil then
        Core.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", entity, heading)
    end
    return ok
end

-- 1.0.2.1 scenario call: same ABI VISE's own curated animation presets use.
function Core.scenario(ped, scenario_hash, heading)
    if ped == nil or scenario_hash == nil then
        return false
    end
    Core.call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", ped, false, false)
    return Core.call(
        "TASK::TASK_START_SCENARIO_IN_PLACE_HASH",
        "h,u32,i32,b,u32,f32,b->",
        ped,
        scenario_hash,
        -1,
        true,
        0,
        heading or 0.0,
        false
    )
end

function Core.clear_tasks(ped)
    if ped ~= nil then
        Core.call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", ped, false, false)
    end
end

return Core
