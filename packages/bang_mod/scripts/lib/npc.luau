-- Bang-Mod NPC picking and the home spot.
--
-- Who you are aiming at comes from the game's own target natives. 1.0.2.1
-- moved several PLAYER:: natives to a 16-byte ped handle, so both shapes are
-- tried (ped handle first, then player index 0) with a 16-byte out buffer for
-- the entity handle, and the answer is validated before anyone acts on it.

local Core = require("@/core")
local Config = require("@/config")

local Npc = {}

local out = buffer.create(16)

local function zero_out()
    buffer.fill(out, 0, 16, 0)
end

local function handle_from_out()
    local h = buffer.readstring(out, 0, 16)
    if not Core.valid_handle(h) then
        return nil
    end
    return h
end

local function try_target(name, sig, arg)
    zero_out()
    local ok, got = Core.call(name, sig, arg, out)
    if not ok or got ~= true then
        return nil
    end
    return handle_from_out()
end

function Npc.aimed(player)
    if player == nil or not Core.natives() then
        return nil
    end
    local candidates = {
        { "PLAYER::GET_PLAYER_TARGET_ENTITY", "h,buf->b", player },
        { "PLAYER::GET_PLAYER_TARGET_ENTITY", "i32,buf->b", 0 },
        { "PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", "h,buf->b", player },
        { "PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", "i32,buf->b", 0 },
    }
    for _, c in ipairs(candidates) do
        local h = try_target(c[1], c[2], c[3])
        if h ~= nil and h ~= player and Core.exists(h) then
            return h
        end
    end
    return nil
end

function Npc.set_home(player)
    if player == nil then
        return false
    end
    local ok, x, y, z = Core.coords(player)
    if not ok then
        return false
    end
    local ok_h, h = Core.heading(player)
    Config.set_home(x, y, z, if ok_h then h else 0.0)
    return true
end

function Npc.home()
    return Config.get_home()
end

function Npc.take_home(player, target)
    local home = Config.get_home()
    if home == nil then
        return false
    end
    if player ~= nil then
        Core.teleport(player, home.x, home.y, home.z, home.h)
    end
    if target ~= nil then
        -- Scene.start places the partner in front of the player right after.
        Core.teleport(target, home.x, home.y, home.z, home.h)
    end
    return true
end

return Npc
