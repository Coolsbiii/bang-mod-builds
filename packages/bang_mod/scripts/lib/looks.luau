-- Bang-Mod looks: sweat and oil. Both ride the game's own ped wetness and
-- sweat state (PED::SET_PED_SWEAT, PED::_SET_PED_WETNESS_AMOUNT,
-- PED::_SET_OUTFIT_WETNESS_LEVEL) so rain, hair, reflections and the outfit
-- shading stay consistent with the rest of the title.

local Core = require("@/core")

local Looks = {}

function Looks.apply(ped, sweat, oil)
    if ped == nil then
        return
    end
    local s = Core.clamp(sweat or 0.0, 0.0, 1.0)
    local o = Core.clamp(oil or 0.0, 0.0, 1.0)

    if s <= 0.001 then
        Core.call("PED::_CLEAR_PED_SWEAT", "h->", ped)
    else
        Core.call("PED::SET_PED_SWEAT", "h,f32->", ped, s)
    end

    if o <= 0.001 then
        Core.call("PED::_SET_PED_WETNESS_AMOUNT", "h,f32->", ped, 0.0)
    else
        Core.call("PED::_SET_PED_WETNESS_AMOUNT", "h,f32->", ped, o)
        Core.call("PED::_SET_OUTFIT_WETNESS_LEVEL", "h,f32->", ped, o)
    end
end

function Looks.clear(ped)
    if ped == nil then
        return
    end
    Core.call("PED::_CLEAR_PED_SWEAT", "h->", ped)
    Core.call("PED::CLEAR_PED_WETNESS", "h->", ped)
end

return Looks
