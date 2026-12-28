-- Bang-Mod positions and animation playback helpers.
--
-- Positions 1 and 2 are stock 1.0.2.1 tease scenarios (twerk, sexy dance). Every
-- further position is a real paired clip: a `.zcd` clip dictionary streamed from
-- mods/stream/addon/bang_mod@<source>_<actor>.zcd, compiled from the VISF
-- .panim packs by tools/panim2vanim.py and listed in `catalog.luau`.
--
-- Actor 0 is the lead (player) and actor 1 the partner; the clip's own root keys
-- place both actors relative to one shared origin, so the director parks both
-- peds on the same spot and heading and the animation does the rest. If a
-- dictionary is missing the side falls back to a stock stand-wait scenario.

local Core = require("@/core")
local Catalog = require("@/catalog")

local Anim = {}

local STAND = 0xC6315488 -- stand and wait
local STAND_CROSSED = 0x240964F6 -- arms crossed, watching

local function paired(source, heat, name)
    return {
        id = source,
        name = name or source,
        source = source,
        heat = heat,
        player = { scenario = STAND, actor = 0 },
        partner = { scenario = STAND, actor = 1 },
    }
end

Anim.POSITIONS = {
    {
        id = "tease_twerk",
        name = "Twerk Tease",
        heat = 5.0,
        spacing = 1.7,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xBEB35F78 },
        partner = { scenario = 0xC6315488 },
    },
    {
        id = "tease_dance",
        name = "Private Dance",
        heat = 6.0,
        spacing = 1.1,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xCB4A4E11 },
        partner = { scenario = 0xCE2530B4 },
    },
}

for _, entry in ipairs(Catalog) do
    Anim.POSITIONS[#Anim.POSITIONS + 1] = paired(entry.source, entry.heat or 12.0, entry.name)
end

Anim.POSITIONS[#Anim.POSITIONS + 1] = {
    id = "watch",
    name = "Watch and Wait",
    heat = 5.0,
    spacing = 1.4,
    lateral = 0.0,
    spacing_z = 0.0,
    player = { scenario = 0xC6315488 },
    partner = { scenario = STAND_CROSSED },
}

function Anim.count()
    return #Anim.POSITIONS
end

function Anim.at(index)
    local n = #Anim.POSITIONS
    if n == 0 then
        return nil
    end
    local i = ((index - 1) % n) + 1
    return Anim.POSITIONS[i], i
end

function Anim.dict_name(source, actor)
    return string.format("bang_mod@%s_%d", source, actor)
end

-- Plays one side of a position. Returns "clip", "stock" or "none" so the
-- caller (and the log) knows which path the game actually took.
function Anim.play_side(ped, part, heading, rate, source)
    if ped == nil or part == nil then
        return "none"
    end
    if source ~= nil and part.actor ~= nil and vise.anim ~= nil and type(vise.anim.play) == "function" then
        local ok_p, res = pcall(vise.anim.play, ped, Anim.dict_name(source, part.actor), "loop", {
            loop = true,
            blend_in = 0.25,
            blend_out = 0.25,
            rate = rate or 1.0,
            auto_request = true,
            timeout = 4.0,
        })
        if ok_p and type(res) == "table" and (res.status == "playing" or res.status == "queued") then
            return "clip"
        end
    end
    if part.scenario ~= nil then
        if Core.scenario(ped, part.scenario, heading) then
            return "stock"
        end
    end
    return "none"
end

function Anim.stop_side(ped)
    if ped == nil then
        return
    end
    if vise.anim ~= nil and vise.anim.stop ~= nil then
        pcall(vise.anim.stop, ped, nil, nil, 0.25)
    end
    Core.clear_tasks(ped)
end

-- True while the clip for this side is still playing (or queued) for `source`.
function Anim.is_side_playing(ped, part, source)
    if ped == nil or part == nil or source == nil or part.actor == nil then
        return false
    end
    if vise.anim == nil or vise.anim.is_playing == nil then
        return false
    end
    local ok, playing = pcall(vise.anim.is_playing, ped, Anim.dict_name(source, part.actor), "loop")
    return ok and playing == true
end

return Anim
