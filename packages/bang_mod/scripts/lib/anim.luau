-- Bang-Mod positions and animation playback helpers.
--
-- Most positions play a real paired clip: a `.zcd` clip dictionary streamed
-- from mods/stream/addon/bang_mod@<source>_<actor>.zcd (built from VISF
-- .panim packs by tools/panim2vanim.py). Actor 0 is the lead (player) and
-- actor 1 the partner; the clip's own root keys place both actors relative to
-- one shared origin, so the director parks both peds on the same spot and
-- heading and the animation does the rest.
--
-- The two tease positions stay on stock 1.0.2.1 scenarios (twerk, sexy dance,
-- seated watch), which always play. Every clip position also names a plain
-- stand-wait scenario as a fallback for a machine where the add-on
-- dictionaries did not load.

local Core = require("@/core")

local Anim = {}

local STAND = 0xC6315488 -- stand and wait
local STAND_CROSSED = 0x240964F6 -- arms crossed, watching

local function paired(source, heat, opts)
    opts = opts or {}
    return {
        id = opts.id or source,
        source = source,
        heat = heat,
        player = { scenario = opts.player_scenario or STAND, actor = opts.player_actor or 0 },
        partner = { scenario = opts.partner_scenario or STAND, actor = opts.partner_actor or 1 },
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
    paired("02_sfm_blowjob_pov", 11.0), -- 3: Blow Job
    paired("02_chair_deepthroat", 12.0), -- 4: Deepthroat
    paired("01_wall_oral", 11.0), -- 5: Wall Blow Job
    paired("04_standing_rear", 11.0), -- 6: Standing
    paired("05_wall_pinned", 12.0), -- 7: Against the Wall
    paired("06_cowgirl", 13.0), -- 8: Cowgirl
    paired("07_reverse_cowgirl", 13.0), -- 9: Reverse Cowgirl
    paired("03_missionary_slow", 13.0), -- 10: Missionary
    paired("04_missionary_fast", 14.0), -- 11: Hard Missionary
    paired("08_doggystyle_slow", 12.0), -- 12: Doggy
    paired("09_doggystyle_fast", 13.0), -- 13: Fast Doggy
    paired("05_sixty_nine", 12.0), -- 14: 69
    paired("10_spooning", 10.0), -- 15: Spooning
    paired("08_amazon", 12.0), -- 16: Amazon
    paired("07_cunnilingus", 11.0), -- 17: Eating Out
    paired("10_facesitting_pleasure", 13.0), -- 18: Face Sit
    paired("10_couch_lap_ride", 12.0), -- 19: Lap Ride
    paired("08_chair_bent_over", 12.0), -- 20: Bent Over
    paired("01_sofa_oral", 11.0), -- 21: Sofa Head
    paired("06_couch_behind", 12.0), -- 22: From Behind
    paired("01_lotus_sitting", 11.0), -- 23: Lotus
    paired("01_sfm_doggy_pov", 12.0), -- 24: Doggy (POV)
    paired("04_sfm_cowgirl_pov", 13.0), -- 25: Cowgirl (POV)
    paired("07_sfm_standing_rear_pov", 12.0), -- 26: Standing (POV)
    paired("12_passionate_missionary", 12.0), -- 27: Passionate Missionary
    paired("06_femdom_cowgirl_slow", 13.0), -- 28: Femdom Cowgirl
    paired("02_femdom_facesit_ride", 13.0), -- 29: Face Sit Ride
    paired("01_chair_oral_sit", 11.0), -- 30: Chair Head
    paired("09_chair_missionary", 12.0), -- 31: Chair Missionary
    paired("02_bed_edge_oral", 11.0), -- 32: Bed Edge Head
    paired("05_bed_69", 12.0), -- 33: Bed 69
    paired("02_sofa_cowgirl_slow", 13.0), -- 34: Sofa Cowgirl
    paired("07_wall_leg_up", 12.0), -- 35: Wall Leg Up
    paired("04_wall_bent_over", 12.0), -- 36: Wall Bent Over
    paired("03_wall_behind", 12.0), -- 37: Wall From Behind
    {
        id = "watch",
        name = "Watch and Wait",
        heat = 5.0,
        spacing = 1.4,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xC6315488 },
        partner = { scenario = STAND_CROSSED },
    },
}

local NAMES = {
    tease_twerk = "Twerk Tease",
    tease_dance = "Private Dance",
    watch = "Watch and Wait",
}

local SOURCE_NAMES = {
    ["02_sfm_blowjob_pov"] = "Blow Job",
    ["02_chair_deepthroat"] = "Deepthroat",
    ["01_wall_oral"] = "Wall Blow Job",
    ["04_standing_rear"] = "Standing",
    ["05_wall_pinned"] = "Against the Wall",
    ["06_cowgirl"] = "Cowgirl",
    ["07_reverse_cowgirl"] = "Reverse Cowgirl",
    ["03_missionary_slow"] = "Missionary",
    ["04_missionary_fast"] = "Hard Missionary",
    ["08_doggystyle_slow"] = "Doggy",
    ["09_doggystyle_fast"] = "Fast Doggy",
    ["05_sixty_nine"] = "69",
    ["10_spooning"] = "Spooning",
    ["08_amazon"] = "Amazon",
    ["07_cunnilingus"] = "Eating Out",
    ["10_facesitting_pleasure"] = "Face Sit",
    ["10_couch_lap_ride"] = "Lap Ride",
    ["08_chair_bent_over"] = "Bent Over",
    ["01_sofa_oral"] = "Sofa Head",
    ["06_couch_behind"] = "From Behind",
    ["01_lotus_sitting"] = "Lotus",
    ["01_sfm_doggy_pov"] = "Doggy (POV)",
    ["04_sfm_cowgirl_pov"] = "Cowgirl (POV)",
    ["07_sfm_standing_rear_pov"] = "Standing (POV)",
    ["12_passionate_missionary"] = "Passionate Missionary",
    ["06_femdom_cowgirl_slow"] = "Femdom Cowgirl",
    ["02_femdom_facesit_ride"] = "Face Sit Ride",
    ["01_chair_oral_sit"] = "Chair Head",
    ["09_chair_missionary"] = "Chair Missionary",
    ["02_bed_edge_oral"] = "Bed Edge Head",
    ["05_bed_69"] = "Bed 69",
    ["02_sofa_cowgirl_slow"] = "Sofa Cowgirl",
    ["07_wall_leg_up"] = "Wall Leg Up",
    ["04_wall_bent_over"] = "Wall Bent Over",
    ["03_wall_behind"] = "Wall From Behind",
}

for _, pos in ipairs(Anim.POSITIONS) do
    local label = NAMES[pos.id]
    if label == nil and pos.source ~= nil then
        label = SOURCE_NAMES[pos.source]
    end
    pos.name = label or pos.id
end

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
