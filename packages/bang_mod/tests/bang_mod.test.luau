-- Offline tests for Bang-Mod, run by VISE's fake game (vise-mod-test).
-- They drive the real package entry: hotkeys, config, looks, scene, home.
-- T.fake only answers inside a test (top-level calls run before the runner
-- handles events), so the fakes are set up in their own first test.

local T = require("vise_test")

T.test("loads and announces itself", function()
    T.logged("Bang-Mod loaded")
end)

T.test("placement math puts the partner in front", function()
    local Core = require("bang_mod/core")
    T.equal(Core.clamp(5, 0, 3), 3)
    T.equal(Core.clamp(-2, 0, 3), 0)

    local x, y = Core.offset_in_front(0, 0, 0, 2.0, 0.0)
    T.near(x, 0.0, 0.001)
    T.near(y, 2.0, 0.001)

    local x2, y2 = Core.offset_in_front(0, 0, math.pi / 2, 2.0, 0.0)
    T.near(x2, -2.0, 0.001)
    T.near(y2, 0.0, 0.001)

    local x3, y3 = Core.offset_in_front(0, 0, 0, 0.0, 1.5)
    T.near(x3, 1.5, 0.001)
    T.near(y3, 0.0, 0.001)
end)

T.test("fake the player ped, the world and the aimed target", function()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("ENTITY::DOES_ENTITY_EXIST", "b", true)
    T.fake("ENTITY::GET_ENTITY_COORDS", "v3", 100.0, 200.0, 30.0)
    T.fake("ENTITY::GET_ENTITY_HEADING", "f32", 0.0)
    T.fake("PLAYER::GET_PLAYER_TARGET_ENTITY", "b", true)
    -- The out buffer sits at 1-based cell 3: a 16-byte handle takes two cells
    -- (lo, hi), so the buffer pointer is the third. Out-buffer kinds have no
    -- "h": write the handle as raw bytes (lo = 2, hi = 0), T.handle's layout.
    T.fake_out_buf(
        "PLAYER::GET_PLAYER_TARGET_ENTITY",
        3,
        "bytes",
        2, 0, 0, 0,
        0, 0, 0, 0,
        0, 0, 0, 0,
        0, 0, 0, 0
    )
end)

T.test("Alt+B toggles the body studio", function()
    T.hold("ALT")
    T.press("B")
    T.wait(600)
    T.release("ALT")
    local off = T.storage_read("bang_mod")
    T.equal(off["body.enabled"], false)

    T.hold("ALT")
    T.press("B")
    T.wait(600)
    T.release("ALT")
    local on = T.storage_read("bang_mod")
    T.equal(on["body.enabled"], true)
end)

T.test("Alt+W turns sweat on and reaches PED::SET_PED_SWEAT", function()
    T.hold("ALT")
    T.press("W")
    T.wait(700)
    T.release("ALT")
    local calls = T.calls("PED::SET_PED_SWEAT", "h,f32")
    T.truthy(#calls > 0)
    T.near(calls[#calls][2], 0.80, 0.05)

    T.hold("ALT")
    T.press("W")
    T.wait(900)
    T.release("ALT")
    T.assert_called("PED::_CLEAR_PED_SWEAT")
end)

T.test("Alt+2 applies the bolt-on preset", function()
    T.hold("ALT")
    T.press("2")
    T.wait(120)
    T.release("ALT")
    T.logged("preset bolton")
end)

T.test("preset values persist through vise.storage", function()
    T.wait(600)
    local data = T.storage_read("bang_mod")
    T.near(data["body.bust"], 1.35, 0.01)
    T.equal(data["body.fake"], true)
end)

T.test("Alt+A toggles auto-cycle", function()
    T.hold("ALT")
    T.press("A")
    T.wait(600)
    T.release("ALT")
    local on = T.storage_read("bang_mod")
    T.equal(on["scene.auto"], true)

    T.hold("ALT")
    T.press("A")
    T.wait(600)
    T.release("ALT")
    local off = T.storage_read("bang_mod")
    T.equal(off["scene.auto"], false)
end)

T.test("Alt+D plays the solo twerk dance", function()
    T.hold("ALT")
    T.press("D")
    T.wait(150)
    T.release("ALT")
    T.logged("dance: stock")
end)

T.test("Alt+F starts a scene with the aimed ped", function()
    T.hold("ALT")
    T.press("F")
    T.wait(250)
    T.release("ALT")
    T.assert_called("ENTITY::SET_ENTITY_COORDS_NO_OFFSET")
    local plays = T.calls("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", "h,u32,i32,b,u32,f32,b")
    local seen = {}
    for _, c in ipairs(plays) do
        seen[c[2]] = true
    end
    T.truthy(seen[0xBEB35F78] == true) -- twerk tease pose on the player
    T.truthy(seen[0xC6315488] == true) -- stand-and-watch pose on the partner
end)

T.test("Alt+N cycles to the next position", function()
    T.hold("ALT")
    T.press("N")
    T.wait(200)
    T.release("ALT")
    local plays = T.calls("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", "h,u32,i32,b,u32,f32,b")
    local seen = {}
    for _, c in ipairs(plays) do
        seen[c[2]] = true
    end
    T.truthy(seen[0xCB4A4E11] == true) -- private dance pose
end)

T.test("Alt+E jumps the heat meter to the finish", function()
    T.hold("ALT")
    T.press("E")
    T.wait(300)
    T.release("ALT")
    T.logged("scene finish")
    -- The finish drives full sweat on the player.
    local hot = false
    for _, c in ipairs(T.calls("PED::SET_PED_SWEAT", "h,f32")) do
        if c[2] >= 0.99 then
            hot = true
        end
    end
    T.truthy(hot, "expected a full-sweat PED::SET_PED_SWEAT call at the finish")
end)

T.test("Alt+H saves home and Alt+Y takes the partner there", function()
    T.hold("ALT")
    T.press("H")
    T.wait(120)
    T.press("Y")
    T.wait(250)
    T.release("ALT")
    local moves = T.calls("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32")
    T.truthy(#moves > 0)
    local last = moves[#moves]
    T.near(last[2].x, 100.0, 0.5)
    T.near(last[2].y, 200.0, 3.0)
end)

T.test("Alt+F again stops the scene and clears ped tasks", function()
    T.hold("ALT")
    T.press("F")
    T.wait(250)
    T.release("ALT")
    T.assert_called("TASK::CLEAR_PED_TASKS_IMMEDIATELY")
end)

T.test("Alt+U summons a catalog ped and starts a scene", function()
    T.fake("VISE::_CREATE_PED", "i32", 1)
    T.fake("VISE::_POOL_FIND_NEAREST", "h", 3)
    T.hold("ALT")
    T.press("U")
    T.wait(600)
    T.release("ALT")
    T.logged("summon: Nudist")
    T.logged("summon ready: Nudist")
    local spawns = T.calls("VISE::_CREATE_PED", "u64,v3,f32")
    T.equal(#spawns, 1)
    T.near(spawns[1][1], 0x0C336006DF2628F4, 2048, "first catalog model hash") -- vise-validate: model-hash
    T.assert_called("VISE::_POOL_FIND_NEAREST")
    T.assert_called("ENTITY::SET_ENTITY_COORDS_NO_OFFSET")
    T.assert_called("TASK::TASK_START_SCENARIO_IN_PLACE_HASH")
end)

T.test("Alt+R dismisses the summoned ped and stops the scene", function()
    T.hold("ALT")
    T.press("R")
    T.wait(300)
    T.release("ALT")
    T.assert_called("ENTITY::DELETE_ENTITY")
    T.assert_called("TASK::CLEAR_PED_TASKS_IMMEDIATELY")
end)
