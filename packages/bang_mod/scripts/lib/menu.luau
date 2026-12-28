-- Bang-Mod menu surface: the vise-menu Extensions page, a slider window in
-- VISE's overlay menu, and the HUD panel.
--
-- Rendering callbacks never touch natives. Slider and button changes are
-- queued in ui_pending / ui_actions and applied by main on the next tick.

local Menu = {}

local ok_bridge, MenuBridge = pcall(require, "menu_bridge")

local bridge = nil
local page = nil

Menu.on = {}
Menu.get = nil -- main sets this to Config.get so the overlay can read settings
Menu.hud = {
    show = false,
    phase = "idle",
    position = "",
    heat = 0.0,
    body = "off",
    jiggle = false,
    sweat = 0.0,
    oil = 0.0,
    auto = false,
}

local ui_pending = {}
local ui_actions = {}

local function call_hook(name, ...)
    local fn = Menu.on[name]
    if fn ~= nil then
        pcall(fn, ...)
    end
end

function Menu.queue_action(name)
    ui_actions[name] = true
end

-- Hands the queued slider values and button presses to main; the tables are
-- swapped out so a callback writing during the drain cannot be lost.
function Menu.drain_ui()
    local pending = ui_pending
    local actions = ui_actions
    ui_pending = {}
    ui_actions = {}
    return pending, actions
end

if ok_bridge and MenuBridge ~= nil then
    bridge = MenuBridge.new()
    page = bridge:add_menu("bang_mod", "Bang-Mod", "Lucia body studio, looks and hot scenes.")
    Menu.bridge = bridge
    Menu.page = page

    page:add_toggle("body_on", "Body Studio (Alt+B)", "Apply or clear the body overrides on the player ped.", true, function(on)
        call_hook("set_body", on)
    end)
    page:add_toggle("fake", "Fake / bolt-on tits", "Bigger, firmer, barely moves.", false, function(on)
        call_hook("set_fake", on)
    end)
    page:add_toggle("jiggle", "Jiggle physics (Alt+G)", "Spring-driven bounce on the chest and ass bones.", true, function(on)
        call_hook("set_jiggle", on)
    end)
    page:add_toggle("breathing", "Idle breathing", "Slow breathing motion on the chest.", true, function(on)
        call_hook("set_breathing", on)
    end)
    page:add_toggle("sweat", "Sweaty (Alt+W)", "Hold her at a heavy sweat.", false, function(on)
        call_hook("set_sweat", on)
    end)
    page:add_toggle("oil", "Oiled up (Alt+O)", "Wet glossy coat over body and outfit.", false, function(on)
        call_hook("set_oil", on)
    end)
    page:add_toggle("talk", "Dirty talk", "Subtitles while a scene runs.", true, function(on)
        call_hook("set_talk", on)
    end)
    page:add_toggle("hud", "HUD panel", "Show the Bang-Mod panel on screen.", true, function(on)
        call_hook("set_hud", on)
    end)
    page:add_toggle("partner_body", "Body studio on the partner too", "Apply the same body studio to a scene partner.", true, function(on)
        call_hook("set_partner_body", on)
    end)
    page:add_toggle("aimed_body", "Body studio on the ped you aim at (Alt+X)", "Apply the studio to Lucia or anyone you aim at; stays on that ped.", false, function(on)
        call_hook("set_aimed", on)
    end)
    page:add_toggle("auto_cycle", "Auto-cycle positions (Alt+A)", "Cycle positions on a timer and open a new round after a finish.", false, function(on)
        call_hook("set_auto", on)
    end)

    page:add_action("p_natural", "Preset: Natural (Alt+1)", "Soft, balanced, natural bounce.", function()
        call_hook("preset", "natural")
    end)
    page:add_action("p_bolton", "Preset: Bolt-On (Alt+2)", "Hard, high, fake bounce.", function()
        call_hook("preset", "bolton")
    end)
    page:add_action("p_bubble", "Preset: Bubble (Alt+4)", "Big ass, bouncy, natural chest.", function()
        call_hook("preset", "bubble")
    end)
    page:add_action("p_petite", "Preset: Petite (Alt+5)", "Smaller, lighter, quicker bounce.", function()
        call_hook("preset", "petite")
    end)
    page:add_action("p_pornstar", "Preset: Pornstar (Alt+3)", "Everything maxed.", function()
        call_hook("preset", "pornstar")
    end)
    page:add_action("body_reset", "Reset Body", "Back to stock proportions.", function()
        call_hook("body_reset")
    end)
    page:add_action("scene_toggle", "Start / stop scene (Alt+F)", "Scene with the ped you aim at, or the last partner.", function()
        call_hook("scene_toggle")
    end)
    page:add_action("tease", "Tease aimed NPC (Alt+T)", "Start the tease poses with the ped you aim at.", function()
        call_hook("tease")
    end)
    page:add_action("dance", "Solo dance (Alt+D)", "Play the twerk tease on the player ped alone.", function()
        call_hook("dance")
    end)
    page:add_action("summon", "Summon someone (Alt+U)", "Call over the next catalog model (nudist, beach, dancer...) and start a scene.", function()
        call_hook("summon")
    end)
    page:add_action("next_pos", "Next position (Alt+N)", "Cycle to the next position.", function()
        call_hook("next_pos")
    end)
    page:add_action("climax", "Climax now (Alt+E)", "Jump the heat meter to the finish.", function()
        call_hook("climax")
    end)
    page:add_action("set_home", "Set home here (Alt+H)", "Save this spot as home.", function()
        call_hook("set_home")
    end)
    page:add_action("take_home", "Take aimed NPC home (Alt+Y)", "Go home together and start a scene.", function()
        call_hook("take_home")
    end)
    page:add_action("reset_all", "Reset Bang-Mod (Alt+R)", "Stop the scene, clear body and looks, stock settings.", function()
        call_hook("reset_all")
    end)
end

local sync_accum = 0.0

function Menu.poll(dt)
    if bridge == nil then
        return
    end
    bridge:poll()
    sync_accum = sync_accum + dt
    if bridge:is_dirty() and sync_accum >= 0.25 then
        sync_accum = 0.0
        bridge:sync(false)
    end
end

-- Mirrors stored settings onto the menu toggles so the page always shows
-- what is actually applied.
function Menu.reflect(get)
    if page == nil then
        return
    end
    page:set_toggle("body_on", get("body.enabled"))
    page:set_toggle("fake", get("body.fake"))
    page:set_toggle("jiggle", get("body.jiggle"))
    page:set_toggle("breathing", get("body.breathing"))
    page:set_toggle("talk", get("scene.dirty_talk"))
    page:set_toggle("hud", get("hud.show"))
    page:set_toggle("partner_body", get("body.partner"))
    page:set_toggle("aimed_body", get("body.aimed"))
    page:set_toggle("auto_cycle", get("scene.auto"))
    page:set_toggle("sweat", (get("looks.sweat") or 0.0) > 0.01)
    page:set_toggle("oil", (get("looks.oil") or 0.0) > 0.01)
end

-- Overlay window: real sliders for every number (vise.ui.on_menu runs on the
-- render thread, so sliders only queue values).
local function slider(id, label, lo, hi, getv)
    local value = getv(id)
    if type(value) ~= "number" then
        value = lo
    end
    local next_value, changed = vise.ui.slider_float(label, value, lo, hi)
    if changed then
        ui_pending[id] = next_value
    end
end

local function toggle(id, label, getv)
    local on, changed = vise.ui.checkbox(label, getv(id) == true)
    if changed then
        ui_pending[id] = on
    end
end

local function draw_studio()
    if Menu.get == nil or vise.ui == nil or vise.ui.window == nil then
        return
    end
    local getv = Menu.get
    vise.ui.window("Bang-Mod Studio", function()
        local info = Menu.hud
        vise.ui.text("Phase: " .. info.phase .. "   Heat: " .. string.format("%.0f%%", info.heat))
        vise.ui.separator()
        vise.ui.text("Body Studio")
        toggle("body.enabled", "Body Studio (Alt+B)", getv)
        toggle("body.fake", "Fake / bolt-on tits", getv)
        slider("body.bust", "Bust size", 0.70, 2.20, getv)
        slider("body.ass", "Ass size", 0.70, 2.20, getv)
        slider("body.nipples", "Nipples", 0.70, 1.80, getv)
        slider("body.waist", "Waist", 0.80, 1.40, getv)
        toggle("body.jiggle", "Jiggle physics (Alt+G)", getv)
        slider("body.jiggle_strength", "Jiggle strength", 0.00, 3.00, getv)
        slider("body.jiggle_speed", "Jiggle speed", 0.40, 2.50, getv)
        toggle("body.breathing", "Idle breathing", getv)
        toggle("body.partner", "Body studio on the partner too", getv)
        toggle("body.aimed", "Body studio on aimed ped (Alt+X)", getv)
        vise.ui.separator()
        vise.ui.text("Looks")
        slider("looks.sweat", "Sweat", 0.00, 1.00, getv)
        slider("looks.oil", "Oil", 0.00, 1.00, getv)
        vise.ui.separator()
        vise.ui.text("Scene")
        slider("scene.speed", "Scene speed", 0.25, 3.00, getv)
        toggle("scene.dirty_talk", "Dirty talk", getv)
        toggle("scene.auto", "Auto-cycle positions (Alt+A)", getv)
        slider("scene.auto_every", "Auto-cycle seconds", 4.00, 60.00, getv)
        toggle("hud.show", "HUD panel", getv)
        if vise.ui.button("Natural") then
            Menu.queue_action("natural")
        end
        vise.ui.same_line()
        if vise.ui.button("Bolt-On") then
            Menu.queue_action("bolton")
        end
        vise.ui.same_line()
        if vise.ui.button("Pornstar") then
            Menu.queue_action("pornstar")
        end
        if vise.ui.button("Start / stop scene") then
            Menu.queue_action("scene")
        end
        vise.ui.same_line()
        if vise.ui.button("Next position") then
            Menu.queue_action("next")
        end
        vise.ui.same_line()
        if vise.ui.button("Climax") then
            Menu.queue_action("climax")
        end
        if vise.ui.button("Summon someone (Alt+U)") then
            Menu.queue_action("summon")
        end
        vise.ui.same_line()
        if vise.ui.button("Reset (Alt+R)") then
            Menu.queue_action("reset")
        end
    end, { x = 880, y = 140, w = 380, h = 460, bg = { 0.06, 0.04, 0.09, 0.94 } })
end

if vise.ui ~= nil and vise.ui.on_menu ~= nil then
    vise.ui.on_menu(function()
        pcall(draw_studio)
    end)
end

function Menu.draw_hud()
    local hud = Menu.hud
    if not hud.show then
        return
    end
    local W = 1920
    if vise.ui ~= nil and vise.ui.viewport_size ~= nil then
        local ok, w = pcall(vise.ui.viewport_size)
        if ok and type(w) == "number" and w > 0 then
            W = w
        end
    end
    local x = W - 336
    if x < 16 then
        x = 16
    end
    local y = 140
    local w = 320
    local h = 122

    vise.ui.draw_rect(x, y, w, h, 0.05, 0.04, 0.08, 0.82, 8.0)
    vise.ui.draw_rect(x, y, 4, h, 1.00, 0.26, 0.52, 0.96, 2.0)
    vise.ui.draw_text(x + 14, y + 8, "BANG-MOD  " .. string.upper(hud.phase) .. (if hud.auto then "  AUTO" else ""), 1.00, 0.55, 0.72, 1.0)
    vise.ui.draw_text(
        x + 14,
        y + 28,
        "Body: " .. hud.body .. "   Jiggle: " .. (if hud.jiggle then "ON" else "OFF"),
        0.95,
        0.96,
        1.00,
        0.95
    )
    vise.ui.draw_text(
        x + 14,
        y + 46,
        string.format("Sweat %.0f%%   Oil %.0f%%", hud.sweat * 100.0, hud.oil * 100.0),
        0.86,
        0.88,
        0.95,
        0.95
    )

    local bar_x = x + 14
    local bar_y = y + 66
    local bar_w = w - 28
    local bar_h = 10
    vise.ui.draw_rect(bar_x, bar_y, bar_w, bar_h, 0.18, 0.18, 0.22, 0.95, 4.0)
    local fill_w = bar_w * (hud.heat / 100.0)
    if fill_w > 0.5 then
        vise.ui.draw_rect(bar_x, bar_y, fill_w, bar_h, 1.00, 0.26, 0.52, 0.95, 4.0)
    end

    vise.ui.draw_text(x + 14, y + 82, hud.position, 0.92, 0.85, 0.95, 0.95)
    vise.ui.draw_text(x + 14, y + 98, "Alt+F scene  Alt+N next  Alt+T tease", 0.66, 0.70, 0.82, 0.9)
end

if vise.ui ~= nil and vise.ui.on_hud ~= nil then
    vise.ui.on_hud(function()
        Menu.draw_hud()
    end)
end

return Menu
