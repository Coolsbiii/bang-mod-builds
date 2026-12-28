-- Bang-Mod positions and animation playback helpers.
--
-- Every position plays two ways:
--   1. clip  - a real anim dictionary + clip through vise.anim.play. Used
--              when the dictionary exists in your build (vise.anim.dict_exists
--              asks the game's STREAMING::DOES_ANIM_DICT_EXIST for us).
--   2. stock - a pair of 1.0.2.1 scenario hashes verified against the game's
--              scenario registry (the same hashes VISE's own curated presets
--              use). This always plays, so a position is never dead air.
--
-- The stock game ships no dedicated clip for every act, so the dict/clip
-- names below are the hook for yours: edit an entry (or add a new position)
-- and save the file. VISE hot-reloads the package while you play.

local Core = require("@/core")

local Anim = {}

Anim.POSITIONS = {
    {
        id = "tease_twerk",
        name = "Twerk Tease",
        heat = 5.0,
        spacing = 1.7,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xBEB35F78, dict = "bang_mod@tease@twerk", clip = "loop" },
        partner = { scenario = 0xC6315488, dict = "bang_mod@tease@watch", clip = "loop" },
    },
    {
        id = "tease_dance",
        name = "Private Dance",
        heat = 6.0,
        spacing = 1.1,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xCB4A4E11, dict = "bang_mod@tease@dance", clip = "loop" },
        partner = { scenario = 0xCE2530B4, dict = "bang_mod@tease@watch", clip = "loop" },
    },
    {
        id = "bj",
        name = "Blow Job",
        heat = 11.0,
        spacing = 0.65,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xC6315488, dict = "bang_mod@bj@giver", clip = "loop" },
        partner = { scenario = 0x74A70E3A, dict = "bang_mod@bj@taker", clip = "loop" },
    },
    {
        id = "standing",
        name = "Standing",
        heat = 11.0,
        spacing = 0.45,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xC6315488, dict = "bang_mod@standing@lead", clip = "loop" },
        partner = { scenario = 0xC6315488, dict = "bang_mod@standing@follow", clip = "loop" },
    },
    {
        id = "wall",
        name = "Against the Wall",
        heat = 12.0,
        spacing = 0.35,
        lateral = 0.35,
        spacing_z = 0.0,
        player = { scenario = 0xC5B2C76A, dict = "bang_mod@wall@lead", clip = "loop" },
        partner = { scenario = 0x8B90CC21, dict = "bang_mod@wall@follow", clip = "loop" },
    },
    {
        id = "cowgirl",
        name = "Cowgirl",
        heat = 13.0,
        spacing = 0.15,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xB8843E57, dict = "bang_mod@cowgirl@under", clip = "loop" },
        partner = { scenario = 0x74A70E3A, dict = "bang_mod@cowgirl@on_top", clip = "loop" },
    },
    {
        id = "missionary",
        name = "Missionary",
        heat = 13.0,
        spacing = 0.45,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xB8843E57, dict = "bang_mod@missionary@under", clip = "loop" },
        partner = { scenario = 0x74A70E3A, dict = "bang_mod@missionary@on_top", clip = "loop" },
    },
    {
        id = "doggy",
        name = "Doggy",
        heat = 12.0,
        spacing = 0.55,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0x22244739, dict = "bang_mod@doggy@lead", clip = "loop" },
        partner = { scenario = 0xC6315488, dict = "bang_mod@doggy@follow", clip = "loop" },
    },
    {
        id = "sixty_nine",
        name = "69",
        heat = 12.0,
        spacing = 0.55,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xB8843E57, dict = "bang_mod@69@lead", clip = "loop" },
        partner = { scenario = 0x74A70E3A, dict = "bang_mod@69@follow", clip = "loop" },
    },
    {
        id = "lap_dance",
        name = "Lap Dance",
        heat = 12.0,
        spacing = 0.45,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xCE2530B4, dict = "bang_mod@lapdance@sit", clip = "loop" },
        partner = { scenario = 0xCB4A4E11, dict = "bang_mod@lapdance@dance", clip = "loop" },
    },
    {
        id = "reverse_cowgirl",
        name = "Reverse Cowgirl",
        heat = 13.0,
        spacing = 0.15,
        lateral = 0.0,
        spacing_z = 0.0,
        player = { scenario = 0xB8843E57, dict = "bang_mod@revcowgirl@under", clip = "loop" },
        partner = { scenario = 0x74A70E3A, dict = "bang_mod@revcowgirl@on_top", clip = "loop" },
    },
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

-- Plays one side of a position. Returns "clip", "stock" or "none" so the
-- caller (and the log) knows which path the game actually took.
function Anim.play_side(ped, part, heading, rate)
    if ped == nil or part == nil then
        return "none"
    end
    if part.dict ~= nil and part.clip ~= nil and vise.anim ~= nil and vise.anim.play ~= nil then
        local ok_d, exists = pcall(vise.anim.dict_exists, part.dict)
        if ok_d and exists == true then
            local ok_p, res = pcall(vise.anim.play, ped, part.dict, part.clip, {
                loop = true,
                blend_in = 0.25,
                blend_out = 0.25,
                rate = rate or 1.0,
            })
            if ok_p and type(res) == "table" and (res.status == "playing" or res.status == "queued") then
                return "clip"
            end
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

return Anim
