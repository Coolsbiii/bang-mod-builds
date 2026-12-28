-- Bang-Mod settings: defaults live here, changes persist through
-- vise.storage under flat dotted keys so any single value can be restored
-- without a JSON schema. The tick loop reads values through Config.get.

local Config = {}

local DEFAULTS = {
    ["body.enabled"] = true,
    ["body.bust"] = 1.00,
    ["body.fake"] = false,
    ["body.ass"] = 1.00,
    ["body.nipples"] = 1.00,
    ["body.waist"] = 1.00,
    ["body.jiggle"] = true,
    ["body.jiggle_strength"] = 1.00,
    ["body.jiggle_speed"] = 1.00,
    ["body.breathing"] = true,
    ["body.partner"] = true,
    ["body.aimed"] = false,
    ["looks.sweat"] = 0.00,
    ["looks.oil"] = 0.00,
    ["scene.speed"] = 1.00,
    ["scene.dirty_talk"] = true,
    ["scene.auto"] = false,
    ["scene.auto_every"] = 12.0,
    ["hud.show"] = true,
}

local values = {}

Config.DEFAULTS = DEFAULTS
Config.HOME_KEY = "home"
Config.PRESETS = {
    natural = { bust = 1.06, fake = false, ass = 1.04, nipples = 1.00, waist = 1.00, jiggle_strength = 1.00, jiggle_speed = 1.00 },
    bolton = { bust = 1.35, fake = true, ass = 1.05, nipples = 1.00, waist = 1.00, jiggle_strength = 0.55, jiggle_speed = 1.50 },
    bubble = { bust = 1.25, fake = false, ass = 1.35, nipples = 1.05, waist = 1.00, jiggle_strength = 1.25, jiggle_speed = 0.90 },
    petite = { bust = 0.90, fake = false, ass = 0.94, nipples = 0.95, waist = 0.94, jiggle_strength = 0.80, jiggle_speed = 1.10 },
    pornstar = { bust = 1.50, fake = true, ass = 1.30, nipples = 1.20, waist = 0.96, jiggle_strength = 1.10, jiggle_speed = 1.30 },
}

-- A stored value only wins when its type fits the default: a mangled
-- storage entry falls back instead of pushing a string into a slider.
local function coerce(key, value)
    local def = DEFAULTS[key]
    if type(def) == "boolean" then
        if type(value) == "boolean" then
            return value
        end
        return def
    end
    if type(def) == "number" then
        if type(value) == "number" and value == value then
            return value
        end
        return def
    end
    return def
end

function Config.load()
    for key, def in pairs(DEFAULTS) do
        values[key] = coerce(key, vise.storage.get(key))
        if values[key] == nil then
            values[key] = def
        end
    end
end

function Config.get(key)
    local v = values[key]
    if v == nil then
        return DEFAULTS[key]
    end
    return v
end

function Config.set(key, value)
    if DEFAULTS[key] == nil then
        return false
    end
    local v = coerce(key, value)
    values[key] = v
    vise.storage.set(key, v)
    return true
end

function Config.toggle(key)
    Config.set(key, not Config.get(key))
    return Config.get(key)
end

function Config.reset_body()
    Config.set("body.bust", 1.00)
    Config.set("body.ass", 1.00)
    Config.set("body.nipples", 1.00)
    Config.set("body.waist", 1.00)
    Config.set("body.fake", false)
    Config.set("body.jiggle_strength", 1.00)
    Config.set("body.jiggle_speed", 1.00)
end

function Config.apply_preset(name)
    local preset = Config.PRESETS[name]
    if preset == nil then
        return false
    end
    Config.set("body.enabled", true)
    for k, v in pairs(preset) do
        Config.set("body." .. k, v)
    end
    return true
end

function Config.get_home()
    local home = vise.storage.get(Config.HOME_KEY)
    if type(home) ~= "table" then
        return nil
    end
    local x, y, z, h = home.x, home.y, home.z, home.h
    if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
        return nil
    end
    return { x = x, y = y, z = z, h = if type(h) == "number" then h else 0.0 }
end

function Config.set_home(x, y, z, heading)
    vise.storage.set(Config.HOME_KEY, { x = x, y = y, z = z, h = heading or 0.0 })
end

return Config
