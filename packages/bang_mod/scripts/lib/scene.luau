-- Bang-Mod scene director: places a partner in front of the player, plays the
-- chosen position (clip when the build has the dictionary, verified stock
-- scenario poses otherwise), runs the heat meter and the dirty talk, and puts
-- both peds back to normal when it ends.

local Core = require("@/core")
local Anim = require("@/anim")
local Looks = require("@/looks")

local Scene = {}

local TALK_TEASE = {
    "Look at you, standing there like a snack.",
    "You like what you see? Say it.",
    "Eyes on me. Don't you dare look away.",
    "Come here. Closer.",
    "I'm gonna make you beg for it.",
    "Take those off. Slow.",
}

local TALK_ACT = {
    "Yeah, just like that.",
    "Look at me while I fuck you.",
    "Harder. Don't stop.",
    "You feel that? That's all you.",
    "Scream for me, baby.",
    "Spread those legs and take it.",
    "Fuck... you're so tight.",
    "That mouth was made for this.",
}

local TALK_FINISH = {
    "Fuck. I'm done for.",
    "That's it... that's the one.",
    "You wrecked me. Good.",
    "Give me a minute. Then we go again.",
}

local state = {
    phase = "idle", -- idle | tease | act | finish
    target = nil,
    remembered = nil,
    pos_idx = 1,
    heat = 0.0,
    place_in = 0.0,
    talk_in = 3.0,
    finishes = 0,
    pos_elapsed = 0.0,
    finish_hold = 0.0,
}

local function pick(list)
    if list == nil or #list == 0 then
        return nil
    end
    return list[math.random(1, #list)]
end

local function say(text, ms)
    if text == nil or vise.subtitle == nil or vise.subtitle.show == nil then
        return
    end
    pcall(vise.subtitle.show, text, ms or 3200)
end

local function place_pair(player, target, pos)
    local ok, px, py, pz = Core.coords(player)
    if not ok then
        return false, 0.0, 0.0
    end
    local ok_h, ph = Core.heading(player)
    if not ok_h then
        ph = 0.0
    end
    if pos.source ~= nil then
        -- Clip positions: both peds stand on one shared origin and heading; the
        -- clip's own root keys place the lead and the partner around it.
        Core.teleport(target, px, py, pz, ph)
        return true, ph, ph
    end
    local tx, ty = Core.offset_in_front(px, py, ph, pos.spacing or 0.5, pos.lateral or 0.0)
    local tz = pz + (pos.spacing_z or 0.0)
    local th = ph + math.pi
    Core.teleport(target, tx, ty, tz, th)
    return true, ph, th
end

local function play_position(player, target, pos, idx)
    local placed, ph, th = place_pair(player, target, pos)
    local rate = 1.0
    local a = Anim.play_side(player, pos.player, ph, rate, pos.source)
    local b = Anim.play_side(target, pos.partner, th, rate, pos.source)
    Core.log(string.format("position %s: %s / %s", tostring(pos.id), a, b))
    if not placed or (a == "none" and b == "none") then
        Core.log(string.format("position %s: nobody moved (%s/%s)", tostring(pos.id), a, b))
    end
end

function Scene.start(player, target, opts)
    if player == nil or target == nil or player == target then
        return false, "target"
    end
    if not Core.exists(target) then
        return false, "missing"
    end
    opts = opts or {}
    local idx = opts.position or state.pos_idx
    if opts.tease then
        idx = 1
    end
    local pos, fixed_idx = Anim.at(idx)
    if pos == nil then
        return false, "no_positions"
    end

    local keep_heat = opts.keep_heat == true
    local previous_heat = if keep_heat then state.heat else 0.0

    state.target = target
    state.remembered = target
    state.pos_idx = fixed_idx
    state.heat = previous_heat
    state.place_in = 1.5
    state.talk_in = 2.5
    state.pos_elapsed = 0.0
    state.finish_hold = 0.0
    state.phase = if opts.tease then "tease" else "act"

    play_position(player, target, pos, fixed_idx)
    say(pos.name .. " - " .. tostring(pick(TALK_TEASE) or "Come here."), 3000)
    return true
end

function Scene.next(player)
    local target = state.target
    if state.phase == "idle" or target == nil or not Core.exists(target) then
        return false
    end
    return Scene.start(player, target, { position = state.pos_idx + 1, keep_heat = true })
end

function Scene.stop(player, target)
    local t = target or state.target
    Anim.stop_side(t)
    if player ~= nil then
        Anim.stop_side(player)
    end
    if t ~= nil then
        Looks.clear(t)
    end
    state.phase = "idle"
    state.target = nil
    state.heat = 0.0
    state.finishes = 0
    state.pos_elapsed = 0.0
    state.finish_hold = 0.0
end

-- Climax now: the heat meter jumps to the edge so the next tick runs the
-- finish block (a tease scene is promoted to an act first).
function Scene.climax()
    if state.phase == "idle" then
        return false
    end
    if state.phase == "tease" then
        state.phase = "act"
    end
    state.heat = 99.999
    return true
end

function Scene.info()
    local name = ""
    if state.phase ~= "idle" then
        local pos = Anim.POSITIONS[state.pos_idx]
        if pos ~= nil then
            name = pos.name
        end
    end
    return {
        phase = state.phase,
        name = name,
        heat = state.heat,
        target = state.target,
        finishes = state.finishes,
    }
end

-- The last ped a scene ran with, if it still exists: lets Alt+F pick the
-- same person again without aiming a second time.
function Scene.last_target()
    local t = state.remembered
    if t ~= nil and Core.exists(t) then
        return t
    end
    return nil
end

-- get(key) reads a Config value.
function Scene.tick(player, dt, get)
    if state.phase == "idle" then
        return
    end
    local target = state.target
    if target == nil or not Core.exists(target) then
        Scene.stop(player)
        return
    end
    local pos = Anim.POSITIONS[state.pos_idx]
    if pos == nil then
        Scene.stop(player)
        return
    end
    state.pos_elapsed = state.pos_elapsed + dt

    -- Keep the partner where the position puts them when the player walks
    -- off or the streamer respawns them, without fighting a working scene.
    state.place_in = state.place_in - dt
    if state.place_in <= 0.0 then
        state.place_in = 0.75
        local ok_p, px, py, pz = Core.coords(player)
        local ok_t, tx, ty, tz = Core.coords(target)
        if ok_p and ok_t then
            local ok_h, ph = Core.heading(player)
            if not ok_h then
                ph = 0.0
            end
            if pos.source ~= nil then
                -- Clip positions share the player's origin and heading.
                local d = Core.distance(tx, ty, tz, px, py, pz)
                if d > 0.6 then
                    Core.teleport(target, px, py, pz, ph)
                    Anim.play_side(target, pos.partner, ph, 1.0, pos.source)
                end
                if not Anim.is_side_playing(player, pos.player, pos.source) then
                    Anim.play_side(player, pos.player, ph, 1.0, pos.source)
                end
                if not Anim.is_side_playing(target, pos.partner, pos.source) then
                    Anim.play_side(target, pos.partner, ph, 1.0, pos.source)
                end
            else
                local want_x, want_y = Core.offset_in_front(px, py, ph, pos.spacing or 0.5, pos.lateral or 0.0)
                local d = Core.distance(tx, ty, tz, want_x, want_y, pz)
                if d > 1.6 then
                    Core.teleport(target, want_x, want_y, pz + (pos.spacing_z or 0.0), ph + math.pi)
                    Anim.play_side(target, pos.partner, ph + math.pi, 1.0)
                end
            end
        end
    end

    -- Heat meter.
    local speed = Core.clamp(get("scene.speed") or 1.0, 0.25, 3.0)
    if state.phase ~= "finish" then
        state.heat = Core.clamp(state.heat + (pos.heat or 8.0) * speed * dt, 0.0, 100.0)
        if state.heat >= 100.0 and state.phase == "act" then
            state.phase = "finish"
            state.finishes = state.finishes + 1
            state.finish_hold = 2.0
            Core.log("scene finish")
            say(pick(TALK_FINISH) or "Fuck. Yes.", 4200)
            Looks.apply(player, 1.0, Core.clamp(0.5 + (get("looks.oil") or 0.0), 0.0, 1.0))
            Looks.apply(target, 0.9, 0.5)
        end
    end

    -- Auto mode: cycle positions on a timer and open the next round after a finish.
    if get("scene.auto") then
        local every = Core.clamp(get("scene.auto_every") or 12.0, 4.0, 60.0)
        if state.phase == "finish" then
            state.finish_hold = state.finish_hold - dt
            if state.finish_hold <= 0.0 then
                Scene.start(player, target, { position = state.pos_idx + 1 })
                return
            end
        elseif state.pos_elapsed >= every then
            Scene.next(player)
            return
        end
    end

    -- Dirty talk.
    if get("scene.dirty_talk") then
        state.talk_in = state.talk_in - dt
        if state.talk_in <= 0.0 then
            state.talk_in = 4.0 + math.random() * 4.0
            local line = nil
            if state.phase == "tease" then
                line = pick(TALK_TEASE)
            elseif state.phase == "act" then
                line = pick(TALK_ACT)
            end
            if line ~= nil then
                say(line, 3000)
            end
        end
    end
end

return Scene
