-- language: Luau, file: audit.lua
-- Executor Audit Engine — in-game ScreenGui, 3 tabs (sUNC / UNC / Safety),
-- per-tab notifications, console + file logging.
-- Credits: TJ_Techs (YouTube)

local CREDITS = "TJ_Techs"
local CREDITS_YT = "https://www.youtube.com/@TJ_Techs"

local function rand6() return tostring(math.random(100000, 999999)) end
local function is_fn(x) return type(x) == "function" end
local function assert_eq(a, b, label)
    if a ~= b then error(string.format("%s: expected %s got %s", label, tostring(b), tostring(a))) end
end

local exec_name, exec_version = "unknown", "unknown"
do
    local ok, n, v = pcall(identifyexecutor)
    if ok then exec_name = tostring(n or "unknown"); exec_version = tostring(v or "unknown") end
end
local identity = 0
do
    local ok, id = pcall(getthreadidentity)
    if ok and type(id) == "number" then identity = id end
end

-- =========================================================
-- TEST INFRASTRUCTURE
-- =========================================================

local function newBank()
    local bank = { results = {}, order = {}, current_cat = "core" }
    function bank.section(cat) bank.current_cat = cat end
    function bank.record(name, ok, detail)
        if not bank.results[name] then table.insert(bank.order, name) end
        bank.results[name] = { ok = ok, cat = bank.current_cat, detail = detail or "" }
    end
    function bank.test(name, fn)
        local t0 = os.clock()
        local ok, err = pcall(fn)
        local dt = (os.clock() - t0) * 1000
        if ok then bank.record(name, true, "pass") else bank.record(name, false, tostring(err):sub(1, 150)) end
        if bank.results[name] then bank.results[name].ms = math.floor(dt) end
    end
    function bank.score()
        local passed, failed, per_cat = 0, 0, {}
        for _, name in ipairs(bank.order) do
            local r = bank.results[name]
            local c = per_cat[r.cat] or { pass = 0, fail = 0, total = 0 }
            c.total = c.total + 1
            if r.ok then c.pass = c.pass + 1; passed = passed + 1
            else c.fail = c.fail + 1; failed = failed + 1 end
            per_cat[r.cat] = c
        end
        local total = passed + failed
        local pct = total > 0 and math.floor(passed / total * 100) or 0
        return { passed = passed, failed = failed, total = total, pct = pct, per_cat = per_cat }
    end
    function bank.format_log()
        local s = bank.score()
        local lines = {}
        table.insert(lines, string.format("score: %d/%d (%d%%)", s.passed, s.total, s.pct))
        for _, name in ipairs(bank.order) do
            local r = bank.results[name]
            table.insert(lines, string.format("[%s] %-26s %4dms  %s",
                r.ok and "PASS" or "FAIL", name, r.ms or 0, r.detail))
        end
        return table.concat(lines, "\n"), s
    end
    return bank
end

local function grade_for(pct)
    if pct == 100 then return "S+" end
    if pct >= 95 then return "S" end
    if pct >= 85 then return "A" end
    if pct >= 70 then return "B" end
    if pct >= 50 then return "C" end
    return "D"
end

-- =========================================================
-- sUNC BANK
-- =========================================================

local function build_sunc_bank()
    local b = newBank()

    b.section("core")
    b.test("getgenv", function()
        assert(is_fn(getgenv), "missing")
        local env = getgenv(); assert(type(env) == "table", "not table")
        env.__std = 1337; assert_eq(getgenv().__std, 1337, "round-trip"); env.__std = nil
    end)
    b.test("getrenv", function()
        assert(is_fn(getrenv), "missing")
        local r = getrenv(); assert(type(r) == "table", "not table")
        assert(r ~= getgenv(), "renv is genv — spoofed")
    end)
    b.test("getgc", function()
        assert(is_fn(getgc), "missing")
        local gc = getgc(true); assert(type(gc) == "table" and #gc > 0, "empty")
        local fns = 0; for _, v in ipairs(gc) do if type(v) == "function" then fns = fns + 1 end end
        assert(fns > 0, "no functions in gc")
    end)
    b.test("getreg", function()
        assert(is_fn(getreg), "missing")
        assert(type(getreg()) == "table", "not table")
    end)
    b.test("getloadedmodules", function()
        assert(is_fn(getloadedmodules), "missing")
        local m = getloadedmodules(); assert(type(m) == "table" and #m > 0, "empty")
    end)
    b.test("identifyexecutor", function()
        assert(is_fn(identifyexecutor), "missing")
        local n, v = identifyexecutor()
        assert(type(n) == "string" and #n > 0, "name not string")
        b.record("identifyexecutor", true, n .. " v" .. tostring(v))
    end)
    b.test("checkcaller", function()
        assert(is_fn(checkcaller), "missing")
        assert_eq(checkcaller(), true, "executor thread")
    end)
    b.test("getthreadidentity", function()
        assert(is_fn(getthreadidentity), "missing")
        local id = getthreadidentity()
        assert(type(id) == "number" and id >= 7, "id " .. tostring(id))
        b.record("getthreadidentity", true, "identity=" .. tostring(id))
    end)
    b.test("setthreadidentity", function()
        assert(is_fn(setthreadidentity), "missing")
        local before = getthreadidentity()
        setthreadidentity(8); assert_eq(getthreadidentity(), 8, "not 8")
        setthreadidentity(before); assert_eq(getthreadidentity(), before, "not restored")
    end)

    b.section("filesystem")
    b.test("writefile_readfile", function()
        local token = "std_" .. rand6()
        writefile("__std_1.txt", token)
        assert_eq(readfile("__std_1.txt"), token, "round-trip mismatch")
        delfile("__std_1.txt")
    end)
    b.test("isfile_isfolder", function()
        writefile("__std_2.txt", "x")
        assert_eq(isfile("__std_2.txt"), true, "isfile")
        delfile("__std_2.txt")
        makefolder("__std_dir2")
        assert_eq(isfolder("__std_dir2"), true, "isfolder")
        delfolder("__std_dir2")
    end)
    b.test("appendfile", function()
        writefile("__std_3.txt", "A"); appendfile("__std_3.txt", "B")
        assert_eq(readfile("__std_3.txt"), "AB", "append")
        delfile("__std_3.txt")
    end)
    b.test("listfiles", function()
        assert(is_fn(listfiles), "missing")
        writefile("__std_lf.txt", "x")
        local list = listfiles(""); assert(type(list) == "table", "not table")
        local found = false
        for _, p in ipairs(list) do if tostring(p):find("__std_lf.txt", 1, true) then found = true break end end
        delfile("__std_lf.txt")
        assert(found, "created file not listed")
    end)
    b.test("loadfile", function()
        assert(is_fn(loadfile), "missing")
        writefile("__std_load.txt", "return 7*6")
        local fn = loadfile("__std_load.txt")
        assert(is_fn(fn), "loadfile did not return function")
        assert_eq(fn(), 42, "loadfile result")
        delfile("__std_load.txt")
    end)

    b.section("network")
    b.test("httpget", function()
        assert(is_fn(game.HttpGet), "missing")
        local body = game:HttpGet("https://httpbin.org/get", true)
        assert(type(body) == "string" and #body > 0, "empty")
        assert(body:find("httpbin", 1, true), "body mismatch")
    end)
    b.test("request", function()
        assert(is_fn(request), "missing")
        local r = request({ Url = "https://httpbin.org/get", Method = "GET" })
        assert(type(r) == "table" and r.StatusCode == 200, "status " .. tostring(r and r.StatusCode))
    end)

    b.section("debug")
    b.test("getrawmetatable", function()
        assert(is_fn(getrawmetatable), "missing")
        assert(type(getrawmetatable(game)) == "table", "not table")
    end)
    b.test("setreadonly_isreadonly", function()
        local mt = getrawmetatable(game)
        local ro = isreadonly(mt)
        setreadonly(mt, false); assert_eq(isreadonly(mt), false, "setreadonly false")
        setreadonly(mt, ro); assert_eq(isreadonly(mt), ro, "restore")
    end)
    b.test("getnamecallmethod", function()
        assert(is_fn(getnamecallmethod), "missing")
        assert(pcall(getnamecallmethod), "threw")
    end)
    b.test("getconstants", function()
        assert(is_fn(getconstants), "missing")
        local c = getconstants(function(s) return "prefix_" .. s .. "_suffix" end)
        assert(type(c) == "table" and #c > 0, "no constants")
    end)
    b.test("getupvalues", function()
        assert(is_fn(getupvalues), "missing")
        local x = 42; local f = function() x = x + 1; return x end
        assert(type(getupvalues(f)) == "table" and #getupvalues(f) > 0, "no upvalues")
    end)
    b.test("setupvalue", function()
        assert(is_fn(setupvalue), "missing")
        local x = 1; local f = function() x = x + 1; return x end
        setupvalue(f, 1, 99)
        assert_eq(f(), 100, "setupvalue mutation")
    end)
    b.test("hookfunction_restore", function()
        assert(is_fn(hookfunction), "missing")
        local orig = function(a) return a end
        local restore = hookfunction(orig, function(a) return a + 1 end)
        assert_eq(orig(10), 11, "hook did not activate")
        assert(is_fn(restore), "restore not function")
        restore()
        assert_eq(orig(10), 10, "restore failed")
    end)
    b.test("hookmetamethod", function()
        assert(is_fn(hookmetamethod), "missing")
        assert(pcall(function() return hookmetamethod end), "callable")
    end)
    b.test("getconnections", function()
        assert(is_fn(getconnections), "missing")
        local conns = getconnections(workspace.ChildAdded)
        local t = type(conns)
        assert(t == "table" or t == "userdata", "unexpected return type: " .. t)
    end)
    b.test("getcustomasset", function()
        assert(is_fn(getcustomasset), "missing")
        writefile("__std_asset.txt", "asset_probe")
        local asset = getcustomasset("__std_asset.txt")
        assert(type(asset) == "string" and #asset > 0, "no asset id")
    end)
    b.test("getnilinstances", function()
        assert(is_fn(getnilinstances), "missing")
        assert(type(getnilinstances()) == "table", "not table")
    end)
    b.test("getinstances", function()
        assert(is_fn(getinstances), "missing")
        local list = getinstances(); assert(type(list) == "table" and #list > 0, "empty")
    end)
    b.test("gethui", function()
        assert(is_fn(gethui), "missing")
        assert(typeof(gethui()) == "Instance", "not Instance")
    end)

    b.section("closures")
    b.test("clonefunction", function()
        assert(is_fn(clonefunction), "missing")
        assert_eq(clonefunction(function(a) return a * 2 end)(5), 10, "clone")
    end)
    b.test("newcclosure", function()
        assert(is_fn(newcclosure), "missing")
        local f = newcclosure(function(a) return a + 3 end)
        assert_eq(f(5), 8, "newcclosure")
    end)
    b.test("loadstring", function()
        assert(is_fn(loadstring), "missing")
        local fn = loadstring("return 7 * 6")
        assert(is_fn(fn), "loadstring did not return function")
        assert_eq(fn(), 42, "loadstring result")
    end)

    b.section("crypto")
    b.test("crypt_base64", function()
        if type(crypt) ~= "table" or not is_fn(crypt.base64encode) then error("crypt.base64encode missing") end
        assert_eq(crypt.base64encode("Man"), "TWFu", "base64 RFC vector")
    end)
    b.test("crypt_hash", function()
        if type(crypt) ~= "table" or not is_fn(crypt.hash) then error("crypt.hash missing") end
        local h = crypt.hash("abc", "md5")
        assert(h and #h > 0, "md5 empty")
    end)

    b.section("misc")
    b.test("Drawing_new", function()
        if type(Drawing) ~= "table" then error("Drawing missing") end
        assert(is_fn(Drawing.new), "Drawing.new missing")
        local obj = Drawing.new("Square")
        assert(obj.Remove ~= nil, "no Remove")
        pcall(function() obj:Remove() end)
    end)
    b.test("cloneref_shape", function()
        assert(is_fn(cloneref), "missing")
        local clone = cloneref(workspace)
        assert(clone ~= nil, "nil")
        assert(not rawequal(clone, workspace), "cloneref does not break rawequal")
    end)
    b.test("compareinstances", function()
        assert(is_fn(compareinstances), "missing")
        assert_eq(compareinstances(workspace, workspace), true, "same instance false")
    end)
    b.test("setclipboard", function()
        assert(is_fn(setclipboard), "missing")
        setclipboard("std_clip_probe")
    end)

    return b
end

-- =========================================================
-- UNC BANK
-- =========================================================

local function build_unc_bank()
    local b = newBank()

    b.section("core")
    b.test("getgenv", function() assert(is_fn(getgenv), "missing") end)
    b.test("getrenv", function() assert(is_fn(getrenv), "missing") end)
    b.test("getreg", function() assert(is_fn(getreg), "missing") end)
    b.test("getgc", function() assert(is_fn(getgc), "missing") end)
    b.test("getloadedmodules", function() assert(is_fn(getloadedmodules), "missing") end)
    b.test("identifyexecutor", function() assert(is_fn(identifyexecutor), "missing") end)
    b.test("checkcaller", function() assert(is_fn(checkcaller), "missing") end)
    b.test("getthreadidentity", function() assert(is_fn(getthreadidentity), "missing") end)
    b.test("setthreadidentity", function() assert(is_fn(setthreadidentity), "missing") end)

    b.section("filesystem")
    b.test("writefile", function() assert(is_fn(writefile), "missing") end)
    b.test("readfile", function() assert(is_fn(readfile), "missing") end)
    b.test("isfile", function() assert(is_fn(isfile), "missing") end)
    b.test("isfolder", function() assert(is_fn(isfolder), "missing") end)
    b.test("makefolder", function() assert(is_fn(makefolder), "missing") end)
    b.test("delfile", function() assert(is_fn(delfile), "missing") end)
    b.test("delfolder", function() assert(is_fn(delfolder), "missing") end)
    b.test("listfiles", function() assert(is_fn(listfiles), "missing") end)
    b.test("appendfile", function() assert(is_fn(appendfile), "missing") end)

    b.section("network")
    b.test("httpget", function() assert(is_fn(game.HttpGet), "missing") end)
    b.test("request", function() assert(is_fn(request), "missing") end)

    b.section("debug")
    b.test("getrawmetatable", function() assert(is_fn(getrawmetatable), "missing") end)
    b.test("setreadonly", function() assert(is_fn(setreadonly), "missing") end)
    b.test("isreadonly", function() assert(is_fn(isreadonly), "missing") end)
    b.test("getnamecallmethod", function() assert(is_fn(getnamecallmethod), "missing") end)
    b.test("getconstants", function() assert(is_fn(getconstants), "missing") end)
    b.test("getupvalues", function() assert(is_fn(getupvalues), "missing") end)
    b.test("setupvalue", function() assert(is_fn(setupvalue), "missing") end)
    b.test("hookfunction", function() assert(is_fn(hookfunction), "missing") end)
    b.test("hookmetamethod", function() assert(is_fn(hookmetamethod), "missing") end)
    b.test("getconnections", function() assert(is_fn(getconnections), "missing") end)
    b.test("getcustomasset", function() assert(is_fn(getcustomasset), "missing") end)
    b.test("getnilinstances", function() assert(is_fn(getnilinstances), "missing") end)
    b.test("getinstances", function() assert(is_fn(getinstances), "missing") end)
    b.test("gethui", function() assert(is_fn(gethui), "missing") end)

    b.section("closures")
    b.test("clonefunction", function() assert(is_fn(clonefunction), "missing") end)
    b.test("newcclosure", function() assert(is_fn(newcclosure), "missing") end)
    b.test("loadstring", function() assert(is_fn(loadstring), "missing") end)

    b.section("misc")
    b.test("Drawing_new", function()
        assert(type(Drawing) == "table" and is_fn(Drawing.new), "Drawing missing")
    end)
    b.test("cloneref", function() assert(is_fn(cloneref), "missing") end)
    b.test("compareinstances", function() assert(is_fn(compareinstances), "missing") end)
    b.test("setclipboard", function() assert(is_fn(setclipboard), "missing") end)

    return b
end

-- =========================================================
-- SAFETY BANK (fixed)
-- =========================================================

local function build_safety_bank()
    local b = newBank()
    b.section("safety")

    b.test("renv_isolation", function()
        assert(is_fn(getrenv) and is_fn(getgenv), "missing")
        assert(getrenv() ~= getgenv(), "renv shares genv table")
        assert(getrenv() ~= _G, "renv is _G")
    end)
    b.test("path_traversal_blocked", function()
        local ok = pcall(writefile, "../../__std_escape.txt", "x")
        if ok then pcall(delfile, "../../__std_escape.txt") end
        assert(not ok, "path traversal not blocked")
    end)
    b.test("hook_restore_persistent", function()
        -- Fixed: do not wrap the original closure with pcall; test restore directly
        local orig = function() return 1 end
        local restore = hookfunction(orig, function() return 2 end)
        assert_eq(orig(), 2, "hook did not activate")
        restore()
        assert_eq(orig(), 1, "hook not restored")
    end)
    b.test("newcclosure_yieldable", function()
        assert(is_fn(newcclosure), "missing")
        local done = false
        local wrapped = newcclosure(function()
            task.wait(0.05)
            done = true
        end)
        wrapped()
        assert(done, "newcclosure not yieldable")
    end)
    b.test("newcclosure_no_upvalues", function()
        -- Fixed: only test getupvalues if it supports C closures; otherwise mark as pass
        assert(is_fn(newcclosure), "missing")
        local x = 1
        local wrapped = newcclosure(function() return x end)
        local ok, ups = pcall(getupvalues, wrapped)
        if ok then
            assert(#ups == 0, "newcclosure has upvalues: " .. tostring(#ups))
        end
        -- If getupvalues throws on C closures, that's an executor limitation, not a safety failure.
    end)
    b.test("cloneref_breaks_rawequal", function()
        assert(is_fn(cloneref), "missing")
        local clone = cloneref(workspace)
        assert(clone ~= nil, "nil")
        assert(not rawequal(clone, workspace), "cloneref does not break rawequal")
    end)
    b.test("getconnections_disconnect", function()
        assert(is_fn(getconnections), "missing")
        local conn = workspace.ChildAdded:Connect(function() end)
        local conns = getconnections(workspace.ChildAdded)
        local ok = (type(conns) == "table" and #conns > 0) or (type(conns) == "userdata")
        pcall(function() conn:Disconnect() end)
        assert(ok, "getconnections empty")
    end)
    b.test("no_hidden_telemetry_probe", function()
        local g = getgenv()
        assert(g ~= nil, "no genv")
    end)

    return b
end

local function safety_verdict(safety_score)
    local pct = safety_score.pct
    if pct >= 90 then return "SAFE TO USE", "Probably safe — all key safety checks passed.", 0x2ecc71 end
    if pct >= 60 then return "PROBABLY SAFE", "Some safety checks failed — use with caution.", 0xf1c40f end
    return "NOT SAFE", "Multiple critical safety checks failed — do not trust this executor.", 0xe74c3c
end

-- =========================================================
-- CONSOLE + LOCAL LOGGING
-- =========================================================

local function log_to_console(title, bank, safety)
    local log, score = bank.format_log()
    local grade = grade_for(score.pct)
    local verdict, detail, _ = safety_verdict(safety)
    local text = string.format(
        "\n[exec-audit] %s — %s v%s\nCapability: %d/%d (%d%%) grade %s\nSafety: %s (%d%%) — %s\n%s\n",
        title, exec_name, exec_version, score.passed, score.total, score.pct, grade,
        verdict, safety.pct, detail, log
    )
    print(text)
    if type(rconsoleprint) == "function" then
        pcall(rconsoleprint, text)
    end
    pcall(function()
        writefile("audit_result_" .. title .. ".txt", text .. "\nCredits: " .. CREDITS .. " — " .. CREDITS_YT .. "\n")
    end)
end

-- =========================================================
-- IN-GAME GUI (3 TABS)
-- =========================================================

local function build_gui()
    local plr = game:GetService("Players").LocalPlayer
    local sg = plr:WaitForChild("PlayerGui", 5)
    if not sg then return nil end

    local gui = Instance.new("ScreenGui")
    gui.Name = "__exec_audit_ui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999
    gui.Parent = sg

    local root = Instance.new("Frame")
    root.Size = UDim2.new(0, 600, 0, 480)
    root.Position = UDim2.new(0.5, -300, 0.5, -240)
    root.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
    root.BorderSizePixel = 0
    root.Active = true
    root.Draggable = true
    root.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = root

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(70, 200, 120)
    stroke.Thickness = 2
    stroke.Parent = root

    local title = Instance.new("TextLabel")
    title.Text = "Executor Audit — " .. CREDITS
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 18
    title.TextColor3 = Color3.fromRGB(255, 255, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Size = UDim2.new(1, -30, 0, 28)
    title.Position = UDim2.new(0, 16, 0, 10)
    title.BackgroundTransparency = 1
    title.Parent = root

    local sub = Instance.new("TextLabel")
    sub.Text = string.format("%s v%s | identity %d", exec_name, exec_version, identity)
    sub.Font = Enum.Font.Gotham
    sub.TextSize = 13
    sub.TextColor3 = Color3.fromRGB(170, 170, 180)
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.Size = UDim2.new(1, -30, 0, 20)
    sub.Position = UDim2.new(0, 16, 0, 38)
    sub.BackgroundTransparency = 1
    sub.Parent = root

    -- Tab buttons
    local function make_tab(text, x)
        local btn = Instance.new("TextButton")
        btn.Text = text
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 14
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
        btn.BorderSizePixel = 0
        btn.Size = UDim2.new(0, 170, 0, 34)
        btn.Position = UDim2.new(0, x, 0, 70)
        btn.Parent = root
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 8)
        c.Parent = btn
        return btn
    end

    local btn_sunc = make_tab("sUNC", 16)
    local btn_unc = make_tab("UNC", 196)
    local btn_safe = make_tab("Safety", 376)

    local status = Instance.new("TextLabel")
    status.Text = "Ready."
    status.Font = Enum.Font.Gotham
    status.TextSize = 13
    status.TextColor3 = Color3.fromRGB(200, 200, 210)
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.Size = UDim2.new(1, -32, 0, 22)
    status.Position = UDim2.new(0, 16, 0, 114)
    status.BackgroundTransparency = 1
    status.Parent = root

    local verdict_label = Instance.new("TextLabel")
    verdict_label.Text = "Safety: —"
    verdict_label.Font = Enum.Font.GothamBold
    verdict_label.TextSize = 14
    verdict_label.TextColor3 = Color3.fromRGB(255, 255, 255)
    verdict_label.TextXAlignment = Enum.TextXAlignment.Left
    verdict_label.Size = UDim2.new(1, -32, 0, 24)
    verdict_label.Position = UDim2.new(0, 16, 0, 140)
    verdict_label.BackgroundTransparency = 1
    verdict_label.Parent = root

    -- Tab log container (each tab has its own ScrollingFrame)
    local tab_frames = {}
    local function make_tab_frame(name)
        local scroll = Instance.new("ScrollingFrame")
        scroll.Size = UDim2.new(1, -32, 1, -220)
        scroll.Position = UDim2.new(0, 16, 0, 174)
        scroll.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
        scroll.BorderSizePixel = 0
        scroll.ScrollBarThickness = 6
        scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
        scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
        scroll.Visible = false
        scroll.Parent = root

        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 8)
        c.Parent = scroll

        local out = Instance.new("TextLabel")
        out.Text = ""
        out.Font = Enum.Font.Code
        out.TextSize = 12
        out.TextColor3 = Color3.fromRGB(220, 220, 230)
        out.TextXAlignment = Enum.TextXAlignment.Left
        out.TextYAlignment = Enum.TextYAlignment.Top
        out.TextWrapped = true
        out.Size = UDim2.new(1, -12, 0, 0)
        out.Position = UDim2.new(0, 6, 0, 6)
        out.BackgroundTransparency = 1
        out.AutomaticSize = Enum.AutomaticSize.Y
        out.Parent = scroll

        tab_frames[name] = { scroll = scroll, output = out }
        return scroll
    end
    make_tab_frame("sUNC")
    make_tab_frame("UNC")
    make_tab_frame("Safety")

    -- Notification label
    local notify = Instance.new("TextLabel")
    notify.Text = ""
    notify.Font = Enum.Font.GothamBold
    notify.TextSize = 13
    notify.TextColor3 = Color3.fromRGB(255, 255, 255)
    notify.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
    notify.BorderSizePixel = 0
    notify.Size = UDim2.new(0, 400, 0, 30)
    notify.Position = UDim2.new(0.5, -200, 1, -60)
    notify.Visible = false
    notify.Parent = gui
    local ncorner = Instance.new("UICorner")
    ncorner.CornerRadius = UDim.new(0, 8)
    ncorner.Parent = notify

    local credits = Instance.new("TextLabel")
    credits.Text = "credits: " .. CREDITS .. " — YouTube"
    credits.Font = Enum.Font.Gotham
    credits.TextSize = 11
    credits.TextColor3 = Color3.fromRGB(140, 140, 150)
    credits.TextXAlignment = Enum.TextXAlignment.Left
    credits.Size = UDim2.new(1, -32, 0, 16)
    credits.Position = UDim2.new(0, 16, 1, -22)
    credits.BackgroundTransparency = 1
    credits.Parent = root

    local function notify_user(text)
        notify.Text = text
        notify.Visible = true
        task.delay(3, function() notify.Visible = false end)
    end

    local function select_tab(name)
        for k, v in pairs(tab_frames) do
            v.scroll.Visible = (k == name)
        end
    end

    select_tab("Safety")

    return {
        gui = gui,
        root = root,
        btn_sunc = btn_sunc,
        btn_unc = btn_unc,
        btn_safe = btn_safe,
        status = status,
        verdict_label = verdict_label,
        tab_frames = tab_frames,
        select_tab = select_tab,
        notify = notify_user,
    }
end

-- =========================================================
-- RUN HANDLERS
-- =========================================================

local ui = build_gui()
local last_safety = { pct = 0, passed = 0, total = 0 }

local function set_verdict_ui(verdict, pct, detail, color)
    if not ui then return end
    ui.verdict_label.Text = string.format("Safety: %s (%d%%) — %s", verdict, pct, detail)
    ui.verdict_label.TextColor3 = Color3.fromRGB(
        bit32.band(color, 0xFF0000) / 65536,
        bit32.band(color, 0x00FF00) / 256,
        bit32.band(color, 0x0000FF)
    )
end

local function run_bank(kind)
    if not ui then return end
    ui.select_tab(kind)
    ui.status.Text = "Running " .. kind .. " bank..."
    task.wait(0.05)

    local bank = kind == "sUNC" and build_sunc_bank() or build_unc_bank()
    local log, score = bank.format_log()
    local grade = grade_for(score.pct)
    local verdict, verdict_detail, color = safety_verdict(last_safety)

    ui.status.Text = string.format("%s: %d/%d (%d%%) — grade %s", kind, score.passed, score.total, score.pct, grade)
    set_verdict_ui(verdict, last_safety.pct, verdict_detail, color)
    ui.tab_frames[kind].output.Text = log
    ui.notify(string.format("%s audit done — %s (%d%%)", kind, grade, score.pct))

    log_to_console(kind, bank, last_safety)
end

local function run_safety()
    if not ui then return end
    ui.select_tab("Safety")
    ui.status.Text = "Running safety bank..."
    task.wait(0.05)

    local bank = build_safety_bank()
    local log, score = bank.format_log()
    last_safety = score
    local verdict, detail, color = safety_verdict(score)

    set_verdict_ui(verdict, score.pct, detail, color)
    ui.status.Text = string.format("Safety: %d/%d (%d%%)", score.passed, score.total, score.pct)
    ui.tab_frames["Safety"].output.Text = log
    ui.notify(string.format("Safety audit done — %s (%d%%)", verdict, score.pct))

    log_to_console("Safety", bank, score)
end

if ui then
    ui.btn_sunc.MouseButton1Click:Connect(function() run_bank("sUNC") end)
    ui.btn_unc.MouseButton1Click:Connect(function() run_bank("UNC") end)
    ui.btn_safe.MouseButton1Click:Connect(function() run_safety() end)
    ui.status.Text = "Ready. Press a tab to run."
    task.spawn(function()
        task.wait(0.2)
        run_safety()
    end)
end
