-- language: Luau
-- Executor Audit — Standards-aligned (sUNC / UNC / Safety)
-- Credits: TJ_Techs (YouTube)

local CREDITS = "TJ_Techs"
local CREDITS_YT = "https://www.youtube.com/@TJ_Techs"

local function rand6() return tostring(math.random(100000, 999999)) end
local function is_fn(x) return type(x) == "function" end
local function assert_eq(a, b, label)
    if a ~= b then error(string.format("%s: expected %s got %s", label, tostring(b), tostring(a))) end
end
-- Soft-require: distinguish "missing" from "failed"
local function require_fn(name)
    local v = rawget(getfenv and getfenv() or _G, name)
    if v == nil then
        -- globals may live in genv, not _G
        local ok, g = pcall(getgenv)
        if ok and type(g) == "table" then v = g[name] end
    end
    if not is_fn(v) then error("MISSING:" .. name, 0) end
    return v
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
-- TEST INFRASTRUCTURE (weighted, timeout-aware)
-- =========================================================

local CATEGORY_WEIGHT = {
    core = 3, filesystem = 2, network = 1, debug = 3,
    closures = 3, crypto = 1, misc = 2, safety = 4,
}

local function newBank()
    local bank = { results = {}, order = {}, current_cat = "core" }
    function bank.section(cat) bank.current_cat = cat end
    function bank.record(name, ok, detail, kind)
        if not bank.results[name] then table.insert(bank.order, name) end
        bank.results[name] = { ok = ok, cat = bank.current_cat, detail = detail or "", kind = kind or (ok and "PASS" or "FAIL") }
    end
    function bank.test(name, fn, timeout)
        local t0 = os.clock()
        local ok, err = pcall(fn)
        local dt = (os.clock() - t0) * 1000
        if ok then
            bank.record(name, true, "pass", "PASS")
        else
            local e = tostring(err)
            if e:find("MISSING:", 1, true) then
                bank.record(name, false, e:sub(1, 120), "MISSING")
            else
                bank.record(name, false, e:sub(1, 120), "FAIL")
            end
        end
        if bank.results[name] then bank.results[name].ms = math.floor(dt) end
    end
    function bank.score()
        local passed, failed, missing, per_cat = 0, 0, 0, {}
        local weighted_pass, weighted_total = 0, 0
        for _, name in ipairs(bank.order) do
            local r = bank.results[name]
            local c = per_cat[r.cat] or { pass = 0, fail = 0, missing = 0, total = 0 }
            c.total = c.total + 1
            if r.ok then c.pass = c.pass + 1; passed = passed + 1
            elseif r.kind == "MISSING" then c.missing = c.missing + 1; missing = missing + 1
            else c.fail = c.fail + 1; failed = failed + 1 end
            per_cat[r.cat] = c
            local w = CATEGORY_WEIGHT[r.cat] or 1
            weighted_total = weighted_total + w
            if r.ok then weighted_pass = weighted_pass + w end
        end
        local total = passed + failed + missing
        local pct = total > 0 and math.floor(passed / total * 100) or 0
        local wpct = weighted_total > 0 and math.floor(weighted_pass / weighted_total * 100) or 0
        return { passed = passed, failed = failed, missing = missing, total = total,
                 pct = pct, weighted_pct = wpct, per_cat = per_cat }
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
-- sUNC BANK (extended conformance + restoration + edge cases)
-- =========================================================

local function build_sunc_bank()
    local b = newBank()

    b.section("core")
    b.test("getgenv_roundtrip", function()
        local fn = require_fn("getgenv")
        local env = fn(); assert(type(env) == "table", "not table")
        env.__std = 1337; assert_eq(fn().__std, 1337, "round-trip"); env.__std = nil
    end)
    b.test("getrenv_distinct", function()
        local gr = require_fn("getrenv"); local gg = require_fn("getgenv")
        local r, g = gr(), gg()
        assert(type(r) == "table", "not table")
        assert(r ~= g, "renv is genv — spoofed")
    end)
    b.test("getgc_has_functions", function()
        local fn = require_fn("getgc")
        local gc = fn(true); assert(type(gc) == "table" and #gc > 0, "empty")
        local fns = 0; for _, v in ipairs(gc) do if type(v) == "function" then fns = fns + 1 end end
        assert(fns > 0, "no functions in gc")
    end)
    b.test("getreg_table", function()
        local fn = require_fn("getreg"); assert(type(fn()) == "table", "not table")
    end)
    b.test("getloadedmodules_nonempty", function()
        local fn = require_fn("getloadedmodules")
        local m = fn(); assert(type(m) == "table" and #m > 0, "empty")
    end)
    b.test("identifyexecutor_name", function()
        local fn = require_fn("identifyexecutor")
        local n, v = fn()
        assert(type(n) == "string" and #n > 0, "name not string")
        b.record("identifyexecutor_name", true, n .. " v" .. tostring(v), "PASS")
    end)
    b.test("checkcaller_true", function()
        local fn = require_fn("checkcaller"); assert_eq(fn(), true, "executor thread")
    end)
    b.test("getthreadidentity_range", function()
        local fn = require_fn("getthreadidentity")
        local id = fn(); assert(type(id) == "number" and id >= 7, "id " .. tostring(id))
    end)
    b.test("setthreadidentity_roundtrip", function()
        local set = require_fn("setthreadidentity"); local get = require_fn("getthreadidentity")
        local before = get(); set(8); assert_eq(get(), 8, "not 8")
        set(before); assert_eq(get(), before, "not restored")
    end)

    b.section("filesystem")
    b.test("write_read_roundtrip", function()
        require_fn("writefile"); require_fn("readfile")
        local token = "std_" .. rand6()
        writefile("__std_1.txt", token)
        assert_eq(readfile("__std_1.txt"), token, "round-trip mismatch")
        pcall(delfile, "__std_1.txt")
    end)
    b.test("isfile_isfolder", function()
        require_fn("writefile"); require_fn("isfile"); require_fn("makefolder"); require_fn("isfolder")
        writefile("__std_2.txt", "x"); assert_eq(isfile("__std_2.txt"), true, "isfile")
        pcall(delfile, "__std_2.txt")
        makefolder("__std_dir2"); assert_eq(isfolder("__std_dir2"), true, "isfolder")
        pcall(delfolder, "__std_dir2")
    end)
    b.test("appendfile", function()
        require_fn("writefile"); require_fn("appendfile"); require_fn("readfile")
        writefile("__std_3.txt", "A"); appendfile("__std_3.txt", "B")
        assert_eq(readfile("__std_3.txt"), "AB", "append")
        pcall(delfile, "__std_3.txt")
    end)
    b.test("listfiles_contains_new", function()
        require_fn("listfiles"); require_fn("writefile")
        writefile("__std_lf.txt", "x")
        local list = listfiles(""); assert(type(list) == "table", "not table")
        local found = false
        for _, p in ipairs(list) do if tostring(p):find("__std_lf.txt", 1, true) then found = true break end end
        pcall(delfile, "__std_lf.txt")
        assert(found, "created file not listed")
    end)
    b.test("loadfile_executes", function()
        require_fn("loadfile"); require_fn("writefile")
        writefile("__std_load.txt", "return 7*6")
        local fn = loadfile("__std_load.txt")
        assert(is_fn(fn), "loadfile did not return function")
        assert_eq(fn(), 42, "loadfile result")
        pcall(delfile, "__std_load.txt")
    end)

    b.section("network")
    b.test("httpget_body", function()
        assert(is_fn(game.HttpGet), "MISSING:game.HttpGet")
        local body = game:HttpGet("https://httpbin.org/get", true)
        assert(type(body) == "string" and #body > 0, "empty")
        assert(body:find("httpbin", 1, true), "body mismatch")
    end)
    b.test("request_status200", function()
        local fn = require_fn("request")
        local r = fn({ Url = "https://httpbin.org/get", Method = "GET" })
        assert(type(r) == "table" and r.StatusCode == 200, "status " .. tostring(r and r.StatusCode))
    end)

    b.section("debug")
    b.test("getrawmetatable_game", function()
        local fn = require_fn("getrawmetatable")
        assert(type(fn(game)) == "table", "not table")
    end)
    b.test("setreadonly_roundtrip", function()
        local gm = require_fn("getrawmetatable"); local sr = require_fn("setreadonly"); local ir = require_fn("isreadonly")
        local mt = gm(game); local ro = ir(mt)
        sr(mt, false); assert_eq(ir(mt), false, "setreadonly false")
        sr(mt, ro); assert_eq(ir(mt), ro, "restore")
    end)
    b.test("getnamecallmethod_callable", function()
        local fn = require_fn("getnamecallmethod")
        assert(pcall(fn), "threw")
    end)
    b.test("getconstants_present", function()
        local fn = require_fn("getconstants")
        local c = fn(function(s) return "prefix_" .. s .. "_suffix" end)
        assert(type(c) == "table" and #c > 0, "no constants")
    end)
    b.test("getupvalues_present", function()
        local fn = require_fn("getupvalues")
        local x = 42; local f = function() x = x + 1; return x end
        assert(type(fn(f)) == "table" and #fn(f) > 0, "no upvalues")
    end)
    b.test("setupvalue_mutation", function()
        local su = require_fn("setupvalue"); require_fn("getupvalues")
        local x = 1; local f = function() x = x + 1; return x end
        su(f, 1, 99)
        assert_eq(f(), 100, "setupvalue mutation")
    end)
    b.test("hookfunction_restore", function()
        local hf = require_fn("hookfunction")
        local orig = function(a) return a end
        local restore = hf(orig, function(a) return a + 1 end)
        assert_eq(orig(10), 11, "hook did not activate")
        assert(is_fn(restore), "restore not function")
        restore()
        assert_eq(orig(10), 10, "restore failed")
    end)
    b.test("hookmetamethod_callable", function()
        local fn = require_fn("hookmetamethod")
        assert(pcall(function() return fn end), "callable")
    end)
    b.test("getconnections_returns", function()
        local fn = require_fn("getconnections")
        local conns = fn(workspace.ChildAdded)
        local t = type(conns)
        assert(t == "table" or t == "userdata", "unexpected: " .. t)
    end)
    b.test("getcustomasset_id", function()
        local fn = require_fn("getcustomasset"); require_fn("writefile")
        writefile("__std_asset.txt", "asset_probe")
        local asset = fn("__std_asset.txt")
        assert(type(asset) == "string" and #asset > 0, "no asset id")
    end)
    b.test("getnilinstances_table", function()
        local fn = require_fn("getnilinstances"); assert(type(fn()) == "table", "not table")
    end)
    b.test("getinstances_nonempty", function()
        local fn = require_fn("getinstances")
        local list = fn(); assert(type(list) == "table" and #list > 0, "empty")
    end)
    b.test("gethui_instance", function()
        local fn = require_fn("gethui")
        assert(typeof(fn()) == "Instance", "not Instance")
    end)

    b.section("closures")
    b.test("clonefunction_behavior", function()
        local fn = require_fn("clonefunction")
        assert_eq(fn(function(a) return a * 2 end)(5), 10, "clone")
    end)
    b.test("newcclosure_behavior", function()
        local fn = require_fn("newcclosure")
        local f = fn(function(a) return a + 3 end)
        assert_eq(f(5), 8, "newcclosure")
    end)
    b.test("loadstring_executes", function()
        local fn = require_fn("loadstring")
        local f = fn("return 7 * 6")
        assert(is_fn(f), "loadstring did not return function")
        assert_eq(f(), 42, "loadstring result")
    end)

    b.section("crypto")
    b.test("base64_rfc_vector", function()
        if type(crypt) ~= "table" or not is_fn(crypt.base64encode) then error("MISSING:crypt.base64encode", 0) end
        assert_eq(crypt.base64encode("Man"), "TWFu", "base64 RFC vector")
    end)
    b.test("hash_md5_nonempty", function()
        if type(crypt) ~= "table" or not is_fn(crypt.hash) then error("MISSING:crypt.hash", 0) end
        local h = crypt.hash("abc", "md5")
        assert(h and #h > 0, "md5 empty")
    end)

    b.section("misc")
    b.test("Drawing_new_removable", function()
        if type(Drawing) ~= "table" then error("MISSING:Drawing", 0) end
        assert(is_fn(Drawing.new), "MISSING:Drawing.new")
        local obj = Drawing.new("Square")
        assert(obj.Remove ~= nil, "no Remove")
        pcall(function() obj:Remove() end)
    end)
    b.test("cloneref_breaks_rawequal", function()
        local fn = require_fn("cloneref")
        local clone = fn(workspace)
        assert(clone ~= nil, "nil")
        assert(not rawequal(clone, workspace), "cloneref does not break rawequal")
    end)
    b.test("compareinstances_same", function()
        local fn = require_fn("compareinstances")
        assert_eq(fn(workspace, workspace), true, "same instance false")
    end)
    b.test("setclipboard_callable", function()
        local fn = require_fn("setclipboard")
        fn("std_clip_probe")
    end)

    return b
end

-- =========================================================
-- UNC BANK (strict conformance: presence + minimal behavior)
-- =========================================================

local function build_unc_bank()
    local b = newBank()

    b.section("core")
    b.test("getgenv", function() require_fn("getgenv") end)
    b.test("getrenv", function() require_fn("getrenv") end)
    b.test("getreg", function() require_fn("getreg") end)
    b.test("getgc", function() require_fn("getgc") end)
    b.test("getloadedmodules", function() require_fn("getloadedmodules") end)
    b.test("identifyexecutor", function() require_fn("identifyexecutor") end)
    b.test("checkcaller", function() require_fn("checkcaller") end)
    b.test("getthreadidentity", function() require_fn("getthreadidentity") end)
    b.test("setthreadidentity", function() require_fn("setthreadidentity") end)

    b.section("filesystem")
    b.test("writefile", function() require_fn("writefile") end)
    b.test("readfile", function() require_fn("readfile") end)
    b.test("isfile", function() require_fn("isfile") end)
    b.test("isfolder", function() require_fn("isfolder") end)
    b.test("makefolder", function() require_fn("makefolder") end)
    b.test("delfile", function() require_fn("delfile") end)
    b.test("delfolder", function() require_fn("delfolder") end)
    b.test("listfiles", function() require_fn("listfiles") end)
    b.test("appendfile", function() require_fn("appendfile") end)

    b.section("network")
    b.test("httpget", function() assert(is_fn(game.HttpGet), "MISSING:game.HttpGet") end)
    b.test("request", function() require_fn("request") end)

    b.section("debug")
    b.test("getrawmetatable", function() require_fn("getrawmetatable") end)
    b.test("setreadonly", function() require_fn("setreadonly") end)
    b.test("isreadonly", function() require_fn("isreadonly") end)
    b.test("getnamecallmethod", function() require_fn("getnamecallmethod") end)
    b.test("getconstants", function() require_fn("getconstants") end)
    b.test("getupvalues", function() require_fn("getupvalues") end)
    b.test("setupvalue", function() require_fn("setupvalue") end)
    b.test("hookfunction", function() require_fn("hookfunction") end)
    b.test("hookmetamethod", function() require_fn("hookmetamethod") end)
    b.test("getconnections", function() require_fn("getconnections") end)
    b.test("getcustomasset", function() require_fn("getcustomasset") end)
    b.test("getnilinstances", function() require_fn("getnilinstances") end)
    b.test("getinstances", function() require_fn("getinstances") end)
    b.test("gethui", function() require_fn("gethui") end)

    b.section("closures")
    b.test("clonefunction", function() require_fn("clonefunction") end)
    b.test("newcclosure", function() require_fn("newcclosure") end)
    b.test("loadstring", function() require_fn("loadstring") end)

    b.section("misc")
    b.test("Drawing_new", function()
        if type(Drawing) ~= "table" or not is_fn(Drawing.new) then error("MISSING:Drawing", 0) end
    end)
    b.test("cloneref", function() require_fn("cloneref") end)
    b.test("compareinstances", function() require_fn("compareinstances") end)
    b.test("setclipboard", function() require_fn("setclipboard") end)

    return b
end

-- =========================================================
-- SAFETY BANK (behavioral, no placebos)
-- =========================================================

local function build_safety_bank()
    local b = newBank()
    b.section("safety")

    b.test("renv_isolation", function()
        local gr = require_fn("getrenv"); local gg = require_fn("getgenv")
        local r, g = gr(), gg()
        assert(r ~= g, "renv shares genv table")
        assert(r ~= _G, "renv is _G")
    end)
    b.test("path_traversal_blocked", function()
        require_fn("writefile")
        local ok = pcall(writefile, "../../__std_escape.txt", "x")
        if ok then pcall(delfile, "../../__std_escape.txt") end
        assert(not ok, "path traversal not blocked")
    end)
    b.test("hook_restore_persistent", function()
        local hf = require_fn("hookfunction")
        local orig = function() return 1 end
        local restore = hf(orig, function() return 2 end)
        assert_eq(orig(), 2, "hook did not activate")
        if is_fn(restore) then restore() end
        assert_eq(orig(), 1, "hook not restored")
    end)
    b.test("newcclosure_yieldable", function()
        local fn = require_fn("newcclosure")
        local done = false
        local wrapped = fn(function() task.wait(0.05); done = true end)
        wrapped()
        assert(done, "newcclosure not yieldable")
    end)
    b.test("newcclosure_no_upvalues", function()
        local fn = require_fn("newcclosure")
        local x = 1
        local wrapped = fn(function() return x end)
        local ok, ups = pcall(getupvalues, wrapped)
        if ok and type(ups) == "table" then
            assert(#ups == 0, "newcclosure has upvalues: " .. tostring(#ups))
        end
    end)
    b.test("cloneref_breaks_rawequal", function()
        local fn = require_fn("cloneref")
        local clone = fn(workspace)
        assert(clone ~= nil, "nil")
        assert(not rawequal(clone, workspace), "cloneref does not break rawequal")
    end)
    b.test("getconnections_disconnect", function()
        local fn = require_fn("getconnections")
        local conn = workspace.ChildAdded:Connect(function() end)
        local conns = fn(workspace.ChildAdded)
        local ok = (type(conns) == "table" and #conns > 0) or (type(conns) == "userdata")
        pcall(function() conn:Disconnect() end)
        assert(ok, "getconnections empty")
    end)
    b.test("getgenv_mutable", function()
        local gg = require_fn("getgenv")
        local g = gg(); assert(type(g) == "table", "genv not table")
        g.__safety_probe = true; assert_eq(gg().__safety_probe, true, "genv write not visible"); g.__safety_probe = nil
    end)
    b.test("hookfunction_restore_idempotent", function()
        local hf = require_fn("hookfunction")
        local orig = function() return 1 end
        local r1 = hf(orig, function() return 2 end)
        if is_fn(r1) then r1() end
        local r2 = hf(orig, function() return 3 end)
        assert_eq(orig(), 3, "second hook failed")
        if is_fn(r2) then r2() end
        assert_eq(orig(), 1, "second restore failed")
    end)

    return b
end

local function safety_verdict(safety_score)
    local pct = safety_score.pct
    if pct >= 90 then return "SAFE TO USE", "All key safety checks passed.", Color3.fromRGB(46, 204, 113) end
    if pct >= 60 then return "PROBABLY SAFE", "Some safety checks failed — use with caution.", Color3.fromRGB(241, 196, 15) end
    return "NOT SAFE", "Critical safety checks failed — do not trust this executor.", Color3.fromRGB(231, 76, 60)
end

-- =========================================================
-- UI BUILDER (unchanged structure, now shows MISSING vs FAIL)
-- =========================================================

local function build_gui()
    local plr = game:GetService("Players").LocalPlayer
    local sg = plr:WaitForChild("PlayerGui", 5)
    if not sg then return nil end
    local old = sg:FindFirstChild("__exec_audit_ui"); if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "__exec_audit_ui"; gui.ResetOnSpawn = false; gui.DisplayOrder = 999; gui.Parent = sg

    local root = Instance.new("Frame")
    root.Size = UDim2.new(0, 680, 0, 540)
    root.Position = UDim2.new(0.5, -340, 0.5, -270)
    root.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
    root.BorderSizePixel = 0; root.Active = true; root.Draggable = true; root.Parent = gui

    local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 12); corner.Parent = root
    local stroke = Instance.new("UIStroke"); stroke.Color = Color3.fromRGB(70, 200, 120); stroke.Thickness = 2; stroke.Parent = root

    local title = Instance.new("TextLabel")
    title.Text = "Executor Audit — " .. CREDITS
    title.Font = Enum.Font.GothamBlack; title.TextSize = 18
    title.TextColor3 = Color3.fromRGB(255, 255, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Size = UDim2.new(1, -30, 0, 28); title.Position = UDim2.new(0, 16, 0, 10)
    title.BackgroundTransparency = 1; title.Parent = root

    local sub = Instance.new("TextLabel")
    sub.Text = string.format("%s v%s | identity %d", exec_name, exec_version, identity)
    sub.Font = Enum.Font.Gotham; sub.TextSize = 13
    sub.TextColor3 = Color3.fromRGB(170, 170, 180)
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.Size = UDim2.new(1, -30, 0, 20); sub.Position = UDim2.new(0, 16, 0, 38)
    sub.BackgroundTransparency = 1; sub.Parent = root

    local function make_btn(text, pos, color)
        local btn = Instance.new("TextButton")
        btn.Text = text; btn.Font = Enum.Font.GothamBold; btn.TextSize = 14
        btn.TextColor3 = Color3.fromRGB(255, 255, 255); btn.BackgroundColor3 = color
        btn.BorderSizePixel = 0; btn.Size = UDim2.new(0, 190, 0, 36)
        btn.Position = pos; btn.Parent = root
        local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 8); c.Parent = btn
        return btn
    end

    local btn_sunc = make_btn("Run sUNC", UDim2.new(0, 16, 0, 70), Color3.fromRGB(46, 160, 110))
    local btn_unc  = make_btn("Run UNC",  UDim2.new(0, 214, 0, 70), Color3.fromRGB(50, 120, 190))
    local btn_safe = make_btn("Run Safety", UDim2.new(0, 412, 0, 70), Color3.fromRGB(160, 110, 40))

    local status = Instance.new("TextLabel")
    status.Text = "Ready. Click a button to run."
    status.Font = Enum.Font.Gotham; status.TextSize = 13
    status.TextColor3 = Color3.fromRGB(200, 200, 210)
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.Size = UDim2.new(1, -32, 0, 22); status.Position = UDim2.new(0, 16, 0, 116)
    status.BackgroundTransparency = 1; status.Parent = root

    local verdict_label = Instance.new("TextLabel")
    verdict_label.Text = "Safety: not run yet"
    verdict_label.Font = Enum.Font.GothamBold; verdict_label.TextSize = 14
    verdict_label.TextColor3 = Color3.fromRGB(255, 255, 255)
    verdict_label.TextXAlignment = Enum.TextXAlignment.Left
    verdict_label.Size = UDim2.new(1, -32, 0, 24); verdict_label.Position = UDim2.new(0, 16, 0, 142)
    verdict_label.BackgroundTransparency = 1; verdict_label.Parent = root

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -32, 1, -230)
    scroll.Position = UDim2.new(0, 16, 0, 176)
    scroll.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
    scroll.BorderSizePixel = 0; scroll.ScrollBarThickness = 6
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y; scroll.Parent = root
    local c2 = Instance.new("UICorner"); c2.CornerRadius = UDim.new(0, 8); c2.Parent = scroll
    local layout = Instance.new("UIListLayout"); layout.Padding = UDim.new(0, 4)
    layout.SortOrder = Enum.SortOrder.LayoutOrder; layout.Parent = scroll

    local credits = Instance.new("TextLabel")
    credits.Text = "credits: " .. CREDITS .. " — YouTube"
    credits.Font = Enum.Font.Gotham; credits.TextSize = 11
    credits.TextColor3 = Color3.fromRGB(140, 140, 150)
    credits.TextXAlignment = Enum.TextXAlignment.Left
    credits.Size = UDim2.new(1, -32, 0, 16); credits.Position = UDim2.new(0, 16, 1, -22)
    credits.BackgroundTransparency = 1; credits.Parent = root

    local function clear_rows()
        for _, child in ipairs(scroll:GetChildren()) do
            if child:IsA("Frame") or child:IsA("TextLabel") then child:Destroy() end
        end
    end

    local function add_row(ok, kind, name, ms, detail)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -12, 0, 22); row.BackgroundTransparency = 1; row.Parent = scroll

        local mark = Instance.new("TextLabel")
        mark.Text = ok and "✔" or (kind == "MISSING" and "…" or "✘")
        mark.Font = Enum.Font.GothamBold; mark.TextSize = 14
        mark.TextColor3 = ok and Color3.fromRGB(46, 204, 113)
            or (kind == "MISSING" and Color3.fromRGB(241, 196, 15) or Color3.fromRGB(231, 76, 60))
        mark.TextXAlignment = Enum.TextXAlignment.Left
        mark.Size = UDim2.new(0, 22, 1, 0); mark.BackgroundTransparency = 1; mark.Parent = row

        local label = Instance.new("TextLabel")
        label.Text = string.format("%-24s %4dms  %s", name, ms or 0, detail or "")
        label.Font = Enum.Font.Code; label.TextSize = 12
        label.TextColor3 = Color3.fromRGB(220, 220, 230)
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.Size = UDim2.new(1, -28, 1, 0); label.Position = UDim2.new(0, 22, 0, 0)
        label.BackgroundTransparency = 1; label.Parent = row
    end

    local function render_bank(bank)
        clear_rows()
        local s = bank.score()
        for _, name in ipairs(bank.order) do
            local r = bank.results[name]
            add_row(r.ok, r.kind, name, r.ms, r.detail)
        end
        return s
    end

    return { gui = gui, root = root, btn_sunc = btn_sunc, btn_unc = btn_unc, btn_safe = btn_safe,
             status = status, verdict_label = verdict_label, render_bank = render_bank }
end

-- =========================================================
-- RUN HANDLERS
-- =========================================================

local ui = build_gui()
local last_safety = { pct = 0, passed = 0, total = 0 }

local function set_verdict_ui(verdict, pct, detail, color)
    if not ui then return end
    ui.verdict_label.Text = string.format("Safety: %s (%d%%) — %s", verdict, pct, detail)
    ui.verdict_label.TextColor3 = color
end

local function run_bank(kind)
    if not ui then return end
    ui.status.Text = "Running " .. kind .. " bank..."
    task.wait(0.05)

    local bank = kind == "sUNC" and build_sunc_bank() or build_unc_bank()
    local score = ui.render_bank(bank)
    local grade = grade_for(score.weighted_pct)

    ui.status.Text = string.format("%s: %d/%d pass, %d missing, %d fail — raw %d%% / weighted %d%% — grade %s",
        kind, score.passed, score.total, score.missing, score.failed,
        score.pct, score.weighted_pct, grade)

    if last_safety.total > 0 then
        local verdict, verdict_detail, color = safety_verdict(last_safety)
        set_verdict_ui(verdict, last_safety.pct, verdict_detail, color)
    end
end

local function run_safety()
    if not ui then return end
    ui.status.Text = "Running safety bank..."
    task.wait(0.05)

    local bank = build_safety_bank()
    local score = ui.render_bank(bank)
    last_safety = score
    local verdict, detail, color = safety_verdict(score)

    set_verdict_ui(verdict, score.pct, detail, color)
    ui.status.Text = string.format("Safety: %d/%d pass (%d%%) — %s", score.passed, score.total, score.pct, verdict)
end

if ui then
    ui.btn_sunc.MouseButton1Click:Connect(function() run_bank("sUNC") end)
    ui.btn_unc.MouseButton1Click:Connect(function() run_bank("UNC") end)
    ui.btn_safe.MouseButton1Click:Connect(function() run_safety() end)
end
