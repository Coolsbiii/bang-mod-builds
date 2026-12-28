-- Bang-Mod entry. Wires the body studio, looks, scene director, NPC picking,
-- the menu surfaces (vise-menu page, overlay studio window, HUD) and the
-- hotkeys. Every native call happens inside the tick handler or an unload
-- handler, as VISE requires.

local Core = require("@/core")
local Config = require("@/config")
local Body = require("@/body")
local Looks = require("@/looks")
local Anim = require("@/anim")
local Scene = require("@/scene")
local Npc = require("@/npc")
local Summon = require("@/summon")
local Menu = require("@/menu")

local ok_bridge, MenuBridge = pcall(require, "menu_bridge")

local function bind(key, opts)
    if ok_bridge and MenuBridge ~= nil then
        return MenuBridge.bind_key(key, opts)
    end
    return function()
        return vise.input.just_pressed(key)
    end
end

local key_body = bind("B", { alt = true })
local key_jiggle = bind("G", { alt = true })
local key_auto = bind("A", { alt = true })
local key_oil = bind("O", { alt = true })
local key_sweat = bind("W", { alt = true })
local key_scene = bind("F", { alt = true })
local key_tease = bind("T", { alt = true })
local key_dance = bind("D", { alt = true })
local key_summon = bind("U", { alt = true })
local key_next = bind("N", { alt = true })
local key_climax = bind("E", { alt = true })
local key_home = bind("H", { alt = true })
local key_take = bind("Y", { alt = true })
local key_reset = bind("R", { alt = true })
local key_aimed = bind("X", { alt = true })
local key_story = bind("K", { alt = true })

-- Entry node of the next story chapter (the prologue file); a flow jump only
-- works once the story controller is in free roam.
local STORY_JUMP_NODE = 0xA03CE927
local key_p1 = bind("1", { alt = true })
local key_p2 = bind("2", { alt = true })
local key_p3 = bind("3", { alt = true })
local key_p4 = bind("4", { alt = true })
local key_p5 = bind("5", { alt = true })

local clock = 0.0
local looks_in = 0.0
local looks_dirty = false
local body_live = false
local partner_live = nil
local aimed_live = nil
local warned_pose = false
local pending_restore = false

local function get(key)
    return Config.get(key)
end

local function toast(text)
    if vise.subtitle ~= nil and vise.subtitle.show ~= nil then
        pcall(vise.subtitle.show, text, 2800)
    end
end

local function do_story_jump()
    if vise.story == nil or vise.story.run_flow == nil then
        toast("Story flow unavailable.")
        return false
    end
    local ok, queued, err = pcall(vise.story.run_flow, STORY_JUMP_NODE)
    if ok and queued == true then
        Core.log("story jump queued")
        toast("Story jump queued.")
        return true
    end
    local why = if ok then tostring(err) else "error"
    Core.log("story jump refused: " .. why)
    toast("Story jump: " .. why)
    return false
end

local function apply_preset(name)
    if not Config.apply_preset(name) then
        return false
    end
    Core.log("preset " .. name)
    toast("Preset: " .. name)
    return true
end

local function do_scene_toggle(player)
    if Scene.info().phase ~= "idle" then
        Scene.stop(player)
        toast("Scene ended.")
        return
    end
    local target = Npc.aimed(player) or Scene.last_target()
    if target == nil then
        toast("Aim at Jason, Lucia or anyone, then press Alt+F.")
        return
    end
    if not Scene.start(player, target, nil) then
        toast("No one to play with.")
    end
end

local function do_tease(player)
    local target = Npc.aimed(player)
    if target == nil then
        toast("Aim at someone first.")
        return
    end
    Scene.start(player, target, { tease = true })
end

local function do_dance(player)
    local ok_h, h = Core.heading(player)
    local mode = Anim.play_side(player, Anim.POSITIONS[1].player, if ok_h then h else 0.0, 1.0)
    if mode == "none" then
        toast("No dance available.")
    else
        Core.log("dance: " .. mode)
        toast("Shake it.")
    end
end

local function do_summon(player)
    if Summon.pending() then
        toast("Someone is already on the way.")
        return
    end
    local ok, label = Summon.summon(player)
    if ok then
        Core.log("summon: " .. tostring(label))
        toast("On the way: " .. tostring(label))
    else
        Core.log("summon failed: " .. tostring(label))
        toast("Could not call anyone over.")
    end
end

local function do_set_home(player)
    if Npc.set_home(player) then
        toast("Home saved.")
    else
        toast("Could not read your position.")
    end
end

local function do_take_home(player)
    local target = Npc.aimed(player) or Scene.last_target()
    if target == nil then
        toast("Aim at the one you're taking home.")
        return
    end
    if Npc.home() == nil then
        toast("No home set. Stand there and press Alt+H.")
        return
    end
    if not Npc.take_home(player, target) then
        toast("Could not get home.")
        return
    end
    Scene.start(player, target, nil)
    toast("Home. Now behave.")
end

local function clear_looks(player)
    if player ~= nil then
        Looks.clear(player)
    end
    local target = Scene.last_target()
    if target ~= nil then
        Looks.clear(target)
    end
end

local function reset_all(player)
    Scene.stop(player)
    Summon.clear()
    Body.clear(player)
    if aimed_live ~= nil then
        Body.clear(aimed_live)
        aimed_live = nil
    end
    clear_looks(player)
    Config.reset_body()
    Config.set("looks.sweat", 0.00)
    Config.set("looks.oil", 0.00)
    toast("Bang-Mod reset.")
end

-- Button presses queued from the overlay studio window, by name.
local actions = {
    natural = function()
        apply_preset("natural")
    end,
    bolton = function()
        apply_preset("bolton")
    end,
    bubble = function()
        apply_preset("bubble")
    end,
    petite = function()
        apply_preset("petite")
    end,
    pornstar = function()
        apply_preset("pornstar")
    end,
    scene = function(player)
        do_scene_toggle(player)
    end,
    next = function(player)
        if Scene.info().phase ~= "idle" then
            Scene.next(player)
        end
    end,
    climax = function()
        Scene.climax()
    end,
    summon = function(player)
        do_summon(player)
    end,
    reset = function(player)
        reset_all(player)
    end,
}

-- vise-menu page hooks. The bridge calls these from Menu.poll() on a tick.
Menu.on.set_body = function(on)
    Config.set("body.enabled", on)
end
Menu.on.set_fake = function(on)
    Config.set("body.fake", on)
end
Menu.on.set_jiggle = function(on)
    Config.set("body.jiggle", on)
end
Menu.on.set_breathing = function(on)
    Config.set("body.breathing", on)
end
Menu.on.set_sweat = function(on)
    Config.set("looks.sweat", if on then 0.80 else 0.00)
end
Menu.on.set_oil = function(on)
    Config.set("looks.oil", if on then 0.85 else 0.00)
end
Menu.on.set_talk = function(on)
    Config.set("scene.dirty_talk", on)
end
Menu.on.set_hud = function(on)
    Config.set("hud.show", on)
end
Menu.on.set_partner_body = function(on)
    Config.set("body.partner", on)
end
Menu.on.set_aimed = function(on)
    Config.set("body.aimed", on)
end
Menu.on.set_auto = function(on)
    Config.set("scene.auto", on)
end
Menu.on.preset = function(name)
    apply_preset(name)
end
Menu.on.body_reset = function()
    Config.reset_body()
end
Menu.on.scene_toggle = function()
    do_scene_toggle(Core.player_ped())
end
Menu.on.tease = function()
    do_tease(Core.player_ped())
end
Menu.on.dance = function()
    do_dance(Core.player_ped())
end
Menu.on.summon = function()
    do_summon(Core.player_ped())
end
Menu.on.next_pos = function()
    Scene.next(Core.player_ped())
end
Menu.on.climax = function()
    Scene.climax()
end
Menu.on.set_home = function()
    do_set_home(Core.player_ped())
end
Menu.on.take_home = function()
    do_take_home(Core.player_ped())
end
Menu.on.reset_all = function()
    reset_all(Core.player_ped())
end

Menu.get = get

vise.events.on("vise.mods.restore_all", function()
    pending_restore = true
end)

-- Other scripts can drive the mod through these exports.
if vise.exports ~= nil and vise.exports.provide ~= nil then
    pcall(vise.exports.provide, "bang_mod.scene.start", function(target)
        local player = Core.player_ped()
        return Scene.start(player, target, nil)
    end)
    pcall(vise.exports.provide, "bang_mod.scene.stop", function()
        Scene.stop(Core.player_ped())
        return true
    end)
    pcall(vise.exports.provide, "bang_mod.preset", function(name)
        return apply_preset(tostring(name))
    end)
    pcall(vise.exports.provide, "bang_mod.heat", function()
        return Scene.info().heat
    end)
    pcall(vise.exports.provide, "bang_mod.story_jump", function()
        return do_story_jump()
    end)
end

Config.load()

vise.on_tick(function(dt)
    if not Core.natives() then
        return
    end
    local step = Core.safe_dt(dt)
    clock = clock + step

    Menu.poll(step)
    Menu.reflect(get)

    local player = Core.player_ped()
    if player == nil then
        return
    end

    -- Slider values and button presses from the overlay studio window.
    local pending_values, pending_actions = Menu.drain_ui()
    for key, value in pairs(pending_values) do
        Config.set(key, value)
    end
    for name in pairs(pending_actions) do
        local fn = actions[name]
        if fn ~= nil then
            pcall(fn, player)
        end
    end

    if pending_restore then
        pending_restore = false
        reset_all(player)
    end

    -- Hotkeys
    if key_body() then
        local on = Config.toggle("body.enabled")
        toast("Body studio " .. (if on then "ON" else "OFF"))
    end
    if key_jiggle() then
        local on = Config.toggle("body.jiggle")
        toast("Jiggle " .. (if on then "ON" else "OFF"))
    end
    if key_auto() then
        local on = Config.toggle("scene.auto")
        toast("Auto cycle " .. (if on then "ON" else "OFF"))
    end
    if key_sweat() then
        local on = Config.get("looks.sweat") < 0.05
        Config.set("looks.sweat", if on then 0.80 else 0.00)
        toast("Sweat " .. (if on then "ON" else "OFF"))
    end
    if key_oil() then
        local on = Config.get("looks.oil") < 0.05
        Config.set("looks.oil", if on then 0.85 else 0.00)
        toast("Oil " .. (if on then "ON" else "OFF"))
    end
    if key_p1() then
        apply_preset("natural")
    end
    if key_p2() then
        apply_preset("bolton")
    end
    if key_p3() then
        apply_preset("pornstar")
    end
    if key_p4() then
        apply_preset("bubble")
    end
    if key_p5() then
        apply_preset("petite")
    end
    if key_scene() then
        do_scene_toggle(player)
    end
    if key_tease() then
        do_tease(player)
    end
    if key_dance() then
        do_dance(player)
    end
    if key_summon() then
        do_summon(player)
    end
    if key_next() then
        if Scene.info().phase == "idle" then
            toast("No scene running.")
        else
            Scene.next(player)
        end
    end
    if key_climax() then
        Scene.climax()
    end
    if key_home() then
        do_set_home(player)
    end
    if key_take() then
        do_take_home(player)
    end
    if key_reset() then
        reset_all(player)
    end
    if key_aimed() then
        local on = Config.toggle("body.aimed")
        toast("Aimed body studio " .. (if on then "ON - aim at her" else "OFF"))
    end
    if key_story() then
        do_story_jump()
    end

    -- Body studio on the player ped.
    local body_on = Config.get("body.enabled")
    if body_on then
        if Body.available() then
            Body.apply(player, get, step, clock)
        elseif not warned_pose then
            warned_pose = true
            Core.log("vise.anim.pose unavailable; body studio idle (update VISE)")
        end
        body_live = true
    elseif body_live then
        Body.clear(player)
        body_live = false
    end

    -- Scene director first: its heat feeds the sweat look below.
    Scene.tick(player, step, get)

    -- A ped called over with Alt+U arrives on a later tick and starts a scene.
    local arrived, arrived_label = Summon.tick(step)
    if arrived ~= nil then
        Core.log("summon ready: " .. tostring(arrived_label))
        if not Scene.start(player, arrived, nil) then
            toast("They arrived but nobody can play.")
        else
            toast(tostring(arrived_label) .. " is here.")
        end
    end

    local info = Scene.info()
    local scene_on = info.phase ~= "idle"
    local heat = info.heat / 100.0

    -- Looks: re-applied twice a second because the game decays sweat and
    -- wetness on its own; cleared once when both sliders hit zero. A running
    -- scene raises sweat with the heat meter, on both peds.
    looks_in = looks_in - step
    if looks_in <= 0.0 then
        looks_in = 0.5
        local sweat = Config.get("looks.sweat")
        if scene_on and heat * 0.85 > sweat then
            sweat = heat * 0.85
        end
        local oil = Config.get("looks.oil")
        if sweat > 0.005 or oil > 0.005 then
            Looks.apply(player, sweat, oil)
            looks_dirty = true
            if scene_on and info.target ~= nil then
                Looks.apply(info.target, sweat * 0.9, oil)
            end
        elseif looks_dirty then
            clear_looks(player)
            looks_dirty = false
        end
    end

    -- The same body studio on the partner while a scene runs.
    local partner = if body_on and Config.get("body.partner") and info.phase ~= "idle" then info.target else nil
    if partner ~= nil and Body.available() then
        Body.apply(partner, get, step, clock)
        partner_live = partner
    elseif partner_live ~= nil and partner_live ~= partner then
        if partner_live ~= player then
            Body.clear(partner_live)
        end
        partner_live = nil
    end

    -- The same body studio on the ped you aim at (Lucia, any NPC, a summoned
    -- guest): the last aimed ped keeps the studio until Alt+X goes off or reset.
    local aimed_on = body_on and Config.get("body.aimed")
    if aimed_on then
        local a = Npc.aimed(player)
        if a ~= nil and a ~= player and a ~= partner then
            aimed_live = a
        end
        if aimed_live ~= nil and (aimed_live == player or aimed_live == partner or not Core.exists(aimed_live)) then
            aimed_live = nil
        end
        if aimed_live ~= nil and Body.available() then
            Body.apply(aimed_live, get, step, clock)
        end
    elseif aimed_live ~= nil then
        Body.clear(aimed_live)
        aimed_live = nil
    end

    -- HUD snapshot (read from the render callback, never written there).
    local hud = Menu.hud
    hud.phase = info.phase
    hud.auto = Config.get("scene.auto")
    hud.position = info.name
    hud.heat = info.heat
    hud.body = if body_on then (if Config.get("body.fake") then "bolt-on" else "studio") else "off"
    hud.jiggle = Config.get("body.jiggle")
    hud.sweat = Config.get("looks.sweat")
    hud.oil = Config.get("looks.oil")
    hud.show = Config.get("hud.show")
end)

vise.on_unload(function(reason)
    if reason == "shutdown" then
        return
    end
    local info = Scene.info()
    local player = Core.player_ped()
    local target = info.target or Scene.last_target()
    Scene.stop(player)
    Summon.clear()
    Body.clear(player)
    if aimed_live ~= nil then
        Body.clear(aimed_live)
        aimed_live = nil
    end
    if target ~= nil then
        Body.clear(target)
    end
    Body.shutdown()
    if player ~= nil then
        Looks.clear(player)
    end
    if target ~= nil then
        Looks.clear(target)
    end
end)

Core.log("Bang-Mod loaded. Alt+B body, Alt+G jiggle, Alt+O oil, Alt+W sweat, Alt+F scene, Alt+T tease, Alt+N next, Alt+E climax, Alt+H home, Alt+Y take home, Alt+R reset.")
