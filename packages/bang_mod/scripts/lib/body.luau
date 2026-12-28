-- Bang-Mod body studio: per-bone scale overrides for proportions plus a
-- spring-driven jiggle model.
--
-- Nothing here edits a game file. Overrides go through VISE's anim pose
-- service (vise.anim.pose, the verified 1.0.2.1 AnimPose FK pass), which
-- writes the frame channels the skeleton pass reads before it evaluates.
--
-- The skeleton pass multiplies a parent's model transform into every child,
-- so a scale on a spine or pelvis bone would scale the whole limb chain under
-- it (a scaled pelvis throws the legs sideways). Only leaf jiggle bones are
-- scaled here: the game's own bust and butt bones (SEC_L/R_Full_Breast,
-- BM_L/R_Breast, MH_L/R_Butt, BM_L/R_Butt, BM_pelvisRear). The names are
-- probed at runtime, so a rig without them simply keeps its natural shape.
--
-- One state per ped (the player and a scene partner can both be overridden);
-- the table is capped so a stream of peds cannot grow it without end.

local Core = require("@/core")

local Body = {}

-- Dedicated leaf jiggle bones of the 1.0.2.1 ped skeleton.
local BUST_BONES = { "SEC_L_Full_Breast", "SEC_R_Full_Breast" }
local BUST_FILL = { "BM_L_Breast", "BM_R_Breast" }
local ASS_BONES = { "MH_L_Butt", "MH_R_Butt" }
local ASS_FILL = { "BM_L_Butt", "BM_R_Butt", "BM_pelvisRear" }
-- A rotation-only breathing breath goes on the upper spine; scaling a spine
-- would scale every child bone (head, arms), so no scale is written there.
local BREATH_BONES = { "SKEL_Spine3" }
-- Waist uses a very small spine scale; 0.2 of the slider travel keeps the
-- inherited upper-body scale under ten percent.
local WAIST_BONES = { "SKEL_Spine1" }
local WAIST_GAIN = 0.2
local FILL_GAIN = 0.7

-- Spring tuning. k in rad^2/s^2 (110 -> about 1.7 Hz), c the damping;
-- both are scaled by jiggle_speed in apply().
local SPRING_K = 110.0
local SPRING_C = 7.6
local ASS_K = 90.0
local ASS_C = 7.0
local SPRING_MAX_M = 0.04
local MAX_PEDS = 3

local states = {}
local state_count = 0

local function pose_api()
    if vise.anim == nil then
        return nil
    end
    return vise.anim.pose
end

function Body.available()
    local pose = pose_api()
    if pose == nil or pose.is_available == nil then
        return false
    end
    local ok, res = pcall(pose.is_available)
    return ok and res == true
end

local function drop_one()
    for ped in pairs(states) do
        states[ped] = nil
        state_count = state_count - 1
        return
    end
end

local function get_state(ped)
    local st = states[ped]
    if st ~= nil then
        return st
    end
    if state_count >= MAX_PEDS then
        drop_one()
    end
    st = {
        bones = nil,
        logged = false,
        springs = {
            bust = { o = 0.0, v = 0.0 },
            ass = { o = 0.0, v = 0.0 },
            prev_vz = 0.0,
            primed = false,
        },
    }
    states[ped] = st
    state_count = state_count + 1
    return st
end

local function probe_list(ped, pose, names, limit)
    local found = {}
    for _, name in ipairs(names) do
        local ok, res = pcall(pose.set, ped, name, { scale = 1.0 })
        if ok and res == true then
            table.insert(found, name)
            if #found >= limit then
                break
            end
        end
    end
    return found
end

local function probe_all(ped, pose)
    local bones = {}
    bones.bust = probe_list(ped, pose, BUST_BONES, 2)
    bones.bust_fill = probe_list(ped, pose, BUST_FILL, 2)
    bones.ass = probe_list(ped, pose, ASS_BONES, 2)
    bones.ass_fill = probe_list(ped, pose, ASS_FILL, 3)
    bones.breath = probe_list(ped, pose, BREATH_BONES, 1)
    bones.waist = probe_list(ped, pose, WAIST_BONES, 1)
    return bones
end

local function step_spring(spring, dt, drive, k, c)
    local force = -k * spring.o - c * spring.v + drive
    spring.v = Core.clamp(spring.v + force * dt, -1.5, 1.5)
    spring.o = Core.clamp(spring.o + spring.v * dt, -SPRING_MAX_M, SPRING_MAX_M)
end

local function add_scale(rows, list, factor)
    if factor == nil or math.abs(factor - 1.0) < 0.0005 then
        return
    end
    for _, bone in ipairs(list) do
        local row = rows[bone]
        if row == nil then
            row = {}
            rows[bone] = row
        end
        local s = row.scale
        if s == nil then
            s = { x = 1.0, y = 1.0, z = 1.0 }
            row.scale = s
        end
        s.x = s.x * factor
        s.y = s.y * factor
        s.z = s.z * factor
    end
end

local function add_rot(rows, list, angle_deg)
    if math.abs(angle_deg) < 0.05 then
        return
    end
    local rad = angle_deg * Core.RAD
    local qx = math.sin(rad * 0.5)
    local qw = math.cos(rad * 0.5)
    for _, bone in ipairs(list) do
        local row = rows[bone]
        if row == nil then
            row = {}
            rows[bone] = row
        end
        row.rot = { x = qx, y = 0.0, z = 0.0, w = qw }
    end
end

local function publish(ped, pose, rows)
    local count = 0
    for _ in pairs(rows) do
        count = count + 1
    end
    if count == 0 then
        return true
    end
    if type(pose.set_many) == "function" then
        local ok, res = pcall(pose.set_many, ped, rows, { weight = 1.0 })
        if ok and res == true then
            return true
        end
        return false
    end
    for bone, row in pairs(rows) do
        pcall(pose.set, ped, bone, row)
    end
    return true
end

-- get(key) reads a Config value, e.g. get("body.bust").
function Body.apply(ped, get, dt, clock)
    if ped == nil or not Body.available() then
        return
    end
    local pose = pose_api()
    local st = get_state(ped)

    if st.bones == nil then
        st.bones = probe_all(ped, pose)
        if not st.logged then
            st.logged = true
            Core.log(string.format(
                "bones: bust=%d/%d ass=%d/%d breath=%d waist=%d",
                #st.bones.bust,
                #st.bones.bust_fill,
                #st.bones.ass,
                #st.bones.ass_fill,
                #st.bones.breath,
                #st.bones.waist
            ))
        end
    end
    local bones = st.bones
    local springs = st.springs

    if #bones.bust == 0 and #bones.bust_fill == 0 and #bones.ass == 0 and #bones.ass_fill == 0 then
        return
    end

    -- Drive the springs from what the body is doing right now: vertical
    -- acceleration from the velocity delta plus a footstep-frequency bounce
    -- whose size follows ground speed.
    local vx, vy, vz = Core.velocity(ped)
    if not springs.primed then
        springs.prev_vz = vz
        springs.primed = true
    end
    local az = (vz - springs.prev_vz) / dt
    springs.prev_vz = vz
    local speed = math.sqrt(vx * vx + vy * vy)
    local bounce = math.sin(clock * 2.0 * math.pi * 3.2) * math.min(speed, 8.0) * 2.4

    local spd = Core.clamp(get("body.jiggle_speed") or 1.0, 0.4, 2.5)
    local strength = 0.0
    if get("body.jiggle") then
        strength = Core.clamp(get("body.jiggle_strength") or 1.0, 0.0, 3.0)
    end
    local fake = get("body.fake") == true

    local bust_k = (if fake then 1.9 else 1.0) * spd * spd
    local bust_c = (if fake then 1.35 else 1.0) * spd
    local bust_gain = if fake then 0.55 else 1.0
    local bust_drive = Core.clamp(-az * 0.09 + bounce, -3.0, 3.0) * strength * bust_gain
    step_spring(springs.bust, dt, bust_drive, SPRING_K * bust_k, SPRING_C * bust_c)

    local ass_drive = Core.clamp(-az * 0.07 + bounce * 0.6, -2.5, 2.5) * strength
    step_spring(springs.ass, dt, ass_drive, ASS_K * spd * spd, ASS_C * spd)

    local breath = 0.0
    if get("body.breathing") then
        breath = math.sin(clock * 2.0 * math.pi * 0.22) * 0.35
    end

    local rows = {}
    local bust_scale = (get("body.bust") or 1.0) * (if fake then 1.12 else 1.0) * (1.0 + springs.bust.o * 0.55)
    local ass_scale = (get("body.ass") or 1.0) * (1.0 + springs.ass.o * 0.45)

    add_scale(rows, bones.bust, bust_scale)
    add_scale(rows, bones.bust_fill, 1.0 + (bust_scale - 1.0) * FILL_GAIN)
    add_scale(rows, bones.ass, ass_scale)
    add_scale(rows, bones.ass_fill, 1.0 + (ass_scale - 1.0) * FILL_GAIN)
    local waist = get("body.waist") or 1.0
    add_scale(rows, bones.waist, 1.0 + (waist - 1.0) * WAIST_GAIN)
    add_rot(rows, bones.breath, breath)

    if not publish(ped, pose, rows) then
        -- The rig changed under us (model swap or respawn): re-probe next tick.
        st.bones = nil
        if not st.warned then
            st.warned = true
            Core.log("pose batch refused; will re-probe bones")
        end
    end
end

-- Drops one ped's overrides (the player or a scene partner).
function Body.clear(ped)
    if ped == nil then
        return
    end
    local pose = pose_api()
    if pose ~= nil and pose.clear ~= nil then
        pcall(pose.clear, ped)
    end
    if states[ped] ~= nil then
        states[ped] = nil
        state_count = state_count - 1
    end
end

-- Drops every override this script published (script unload).
function Body.shutdown()
    local pose = pose_api()
    if pose ~= nil and pose.clear_all ~= nil then
        pcall(pose.clear_all)
    end
    states = {}
    state_count = 0
end

return Body
