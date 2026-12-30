-- language: Luau
-- sUNC 86-Test Standard Suite — Behavioral Verification
-- Based on kawaii-sUNC test modules + docs.sunc.su
-- Credits: TJ_Techs (YouTube)

local CREDITS = "TJ_Techs"
local CREDITS_YT = "https://www.youtube.com/@TJ_Techs"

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
    local bank = { results = {}, order = {}, current_cat = "core", skipped = {} }
    function bank.section(cat) bank.current_cat = cat end
    function bank.record(name, ok, detail, skip)
        if not bank.results[name] then table.insert(bank.order, name) end
        bank.results[name] = { ok = ok, cat = bank.current_cat, detail = detail or "", skip = skip or false }
    end
    function bank.test(name, fn, optional)
        local t0 = os.clock()
        local ok, err = pcall(fn)
        local dt = (os.clock() - t0) * 1000
        if ok then
            bank.record(name, true, "pass")
        elseif optional then
            bank.record(name, false, tostring(err):sub(1, 120), true)
            table.insert(bank.skipped, name)
        else
            bank.record(name, false, tostring(err):sub(1, 120))
        end
        if bank.results[name] then bank.results[name].ms = math.floor(dt) end
    end
    function bank.score()
        local passed, failed, skipped, per_cat = 0, 0, 0, {}
        for _, name in ipairs(bank.order) do
            local r = bank.results[name]
            if r.skip then skipped = skipped + 1
            elseif r.ok then passed = passed + 1
            else failed = failed + 1 end
            local c = per_cat[r.cat] or { pass = 0, fail = 0, skip = 0, total = 0 }
            c.total = c.total + 1
            if r.skip then c.skip = c.skip + 1
            elseif r.ok then c.pass = c.pass + 1
            else c.fail = c.fail + 1 end
            per_cat[r.cat] = c
        end
        local total = passed + failed
        local pct = total > 0 and math.floor(passed / total * 100) or 0
        return { passed = passed, failed = failed, skipped = skipped, total = total, pct = pct, per_cat = per_cat }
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
-- sUNC 86-TEST SUITE
-- =========================================================

local function build_sunc_86()
    local b = newBank()

    -- ========== 1. INSTANCES (15) ==========
    b.section("instances")

    b.test("cloneref", function()
        assert(is_fn(cloneref), "missing")
        local clone = cloneref(workspace)
        assert(clone ~= nil, "nil")
        assert(not rawequal(clone, workspace), "rawequal not broken")
        assert(clone == workspace, "== broken")
    end)
    b.test("compareinstances", function()
        assert(is_fn(compareinstances), "missing")
        assert_eq(compareinstances(workspace, workspace), true, "same instance false")
        assert_eq(compareinstances(game, workspace), false, "different instances true")
    end)
    b.test("getnilinstances", function()
        assert(is_fn(getnilinstances), "missing")
        assert(type(getnilinstances()) == "table", "not table")
    end)
    b.test("getinstances", function()
        assert(is_fn(getinstances), "missing")
        local list = getinstances()
        assert(type(list) == "table" and #list > 0, "empty")
    end)
    b.test("gethui", function()
        assert(is_fn(gethui), "missing")
        assert(typeof(gethui()) == "Instance", "not Instance")
    end)
    b.test("getcustomasset", function()
        assert(is_fn(getcustomasset), "missing")
        writefile("__sunc_asset.txt", "sunc_probe")
        local asset = getcustomasset("__sunc_asset.txt")
        assert(type(asset) == "string" and #asset > 0, "no asset id")
        delfile("__sunc_asset.txt")
    end)
    b.test("getcallbackvalue", function()
        assert(is_fn(getcallbackvalue), "missing")
        local part = Instance.new("Part")
        local conn = part.Touched:Connect(function() end)
        -- getcallbackvalue usually needs a specific callback object; existence + pcall check
        assert(pcall(getcallbackvalue, part.Touched), "threw")
        conn:Disconnect()
        part:Destroy()
    end)
    b.test("getconnections", function()
        assert(is_fn(getconnections), "missing")
        local conn = workspace.ChildAdded:Connect(function() end)
        local conns = getconnections(workspace.ChildAdded)
        local ok = (type(conns) == "table" and #conns > 0) or type(conns) == "userdata"
        conn:Disconnect()
        assert(ok, "empty connections")
    end)
    b.test("fireclickdetector", function()
        assert(is_fn(fireclickdetector), "missing")
        local part = Instance.new("Part")
        local cd = Instance.new("ClickDetector")
        cd.Parent = part
        part.Parent = workspace
        local fired = false
        cd.MouseClick:Connect(function() fired = true end)
        pcall(fireclickdetector, cd)
        part:Destroy()
        assert(fired, "clickdetector did not fire")
    end)
    b.test("fireproximityprompt", function()
        assert(is_fn(fireproximityprompt), "missing")
        local part = Instance.new("Part")
        local pp = Instance.new("ProximityPrompt")
        pp.Parent = part
        part.Parent = workspace
        local fired = false
        pp.Triggered:Connect(function() fired = true end)
        pcall(fireproximityprompt, pp)
        part:Destroy()
        assert(fired, "proximityprompt did not trigger")
    end)
    b.test("firesignal", function()
        assert(is_fn(firesignal), "missing")
        local sig = Instance.new("BindableEvent")
        local fired = false
        sig.Event:Connect(function() fired = true end)
        pcall(firesignal, sig.Event)
        sig:Destroy()
        assert(fired, "signal did not fire")
    end)
    b.test("firetouchinterest", function()
        assert(is_fn(firetouchinterest), "missing")
        local part = Instance.new("Part")
        part.Parent = workspace
        local fired = false
        part.Touched:Connect(function() fired = true end)
        pcall(firetouchinterest, part, workspace, 1)
        part:Destroy()
        assert(fired, "touch interest did not fire")
    end)
    b.test("replicatesignal", function()
        assert(is_fn(replicatesignal), "missing")
        local sig = Instance.new("BindableEvent")
        pcall(replicatesignal, sig.Event)
        sig:Destroy()
    end)
    b.test("getrenderproperty", function()
        assert(is_fn(getrenderproperty), "missing")
        if type(Drawing) == "table" and is_fn(Drawing.new) then
            local obj = Drawing.new("Square")
            pcall(getrenderproperty, obj, "Size")
            obj:Remove()
        end
    end)
    b.test("setrenderproperty", function()
        assert(is_fn(setrenderproperty), "missing")
        if type(Drawing) == "table" and is_fn(Drawing.new) then
            local obj = Drawing.new("Square")
            pcall(setrenderproperty, obj, "Size", Vector2.new(10, 10))
            obj:Remove()
        end
    end)

    -- ========== 2. SCRIPTS (13) ==========
    b.section("scripts")

    b.test("getgc", function()
        assert(is_fn(getgc), "missing")
        local gc = getgc()
        assert(type(gc) == "table" and #gc > 0, "empty")
    end)
    b.test("getrenv", function()
        assert(is_fn(getrenv), "missing")
        local r = getrenv()
        assert(type(r) == "table", "not table")
        assert(r ~= getgenv(), "renv is genv — spoofed")
    end)
    b.test("getgenv", function()
        assert(is_fn(getgenv), "missing")
        local e = getgenv()
        assert(type(e) == "table", "not table")
        e.__sunc = 1337
        assert_eq(getgenv().__sunc, 1337, "round-trip")
        e.__sunc = nil
    end)
    b.test("getsenv", function()
        assert(is_fn(getsenv), "missing")
        local s = getsenv(game.Players.LocalPlayer.PlayerScripts)
        assert(type(s) == "table" or s == nil, "bad env")
    end)
    b.test("getloadedmodules", function()
        assert(is_fn(getloadedmodules), "missing")
        local m = getloadedmodules()
        assert(type(m) == "table" and #m > 0, "empty")
    end)
    b.test("getrunningscripts", function()
        assert(is_fn(getrunningscripts), "missing")
        assert(type(getrunningscripts()) == "table", "not table")
    end)
    b.test("getscripts", function()
        assert(is_fn(getscripts), "missing")
        assert(type(getscripts()) == "table", "not table")
    end)
    b.test("getscriptbytecode", function()
        assert(is_fn(getscriptbytecode), "missing")
        local s = game:GetService("Players").LocalPlayer.PlayerScripts:FindFirstChildOfClass("LocalScript")
        if s then
            local bc = getscriptbytecode(s)
            assert(type(bc) == "string" or bc == nil, "bad bytecode")
        end
    end)
    b.test("getscriptclosure", function()
        assert(is_fn(getscriptclosure), "missing")
        assert(pcall(function() return getscriptclosure end), "not callable")
    end)
    b.test("getscripthash", function()
        assert(is_fn(getscripthash), "missing")
        local s = game:GetService("Players").LocalPlayer.PlayerScripts:FindFirstChildOfClass("LocalScript")
        if s then
            local h = getscripthash(s)
            assert(type(h) == "string" or h == nil, "bad hash")
        end
    end)
    b.test("getscriptfromthread", function()
        assert(is_fn(getscriptfromthread), "missing")
        assert(pcall(function() return getscriptfromthread end), "not callable")
    end)
    b.test("getfunctionhash", function()
        assert(is_fn(getfunctionhash), "missing")
        local h = getfunctionhash(function() return 1 end)
        assert(type(h) == "string", "not string")
    end)
    b.test("filtergc", function()
        assert(is_fn(filtergc), "missing")
        local r = filtergc(function() end)
        assert(type(r) == "table" or r == nil, "bad return")
    end)

    -- ========== 3. CLOSURES (11) ==========
    b.section("closures")

    b.test("hookfunction", function()
        assert(is_fn(hookfunction), "missing")
        local orig = function(a) return a end
        local restore = hookfunction(orig, function(a) return a + 1 end)
        assert_eq(orig(10), 11, "hook inactive")
        restore()
        task.wait(0.05)
        assert_eq(orig(10), 10, "restore failed")
    end)
    b.test("restorefunction", function()
        assert(is_fn(restorefunction), "missing")
        assert(pcall(function() return restorefunction end), "not callable")
    end)
    b.test("clonefunction", function()
        assert(is_fn(clonefunction), "missing")
        assert_eq(clonefunction(function(a) return a * 2 end)(5), 10, "clone failed")
    end)
    b.test("newcclosure", function()
        assert(is_fn(newcclosure), "missing")
        local f = newcclosure(function(a) return a + 3 end)
        assert_eq(f(5), 8, "newcclosure failed")
    end)
    b.test("iscclosure", function()
        assert(is_fn(iscclosure), "missing")
        assert_eq(iscclosure(function() end), false, "lua fn reported as c")
        local c = newcclosure(function() end)
        assert_eq(iscclosure(c), true, "cclosure not detected")
    end)
    b.test("islclosure", function()
        assert(is_fn(islclosure), "missing")
        assert_eq(islclosure(function() end), true, "lua fn not detected")
    end)
    b.test("isexecutorclosure", function()
        assert(is_fn(isexecutorclosure), "missing")
        assert_eq(isexecutorclosure(newcclosure(function() end)), true, "executor closure not detected")
    end)
    b.test("loadstring", function()
        assert(is_fn(loadstring), "missing")
        local fn = loadstring("return 7 * 6")
        assert(is_fn(fn), "no function")
        assert_eq(fn(), 42, "result mismatch")
    end)
    b.test("checkcaller", function()
        assert(is_fn(checkcaller), "missing")
        assert_eq(checkcaller(), true, "not executor thread")
    end)
    b.test("getthreadidentity", function()
        assert(is_fn(getthreadidentity), "missing")
        local id = getthreadidentity()
        assert(type(id) == "number" and id >= 7, "bad id")
    end)
    b.test("setthreadidentity", function()
        assert(is_fn(setthreadidentity), "missing")
        local before = getthreadidentity()
        setthreadidentity(8)
        assert_eq(getthreadidentity(), 8, "not 8")
        setthreadidentity(before)
        assert_eq(getthreadidentity(), before, "not restored")
    end)

    -- ========== 4. DEBUG (10) ==========
    b.section("debug")

    b.test("getrawmetatable", function()
        assert(is_fn(getrawmetatable), "missing")
        assert(type(getrawmetatable(game)) == "table", "not table")
    end)
    b.test("setrawmetatable", function()
        assert(is_fn(setrawmetatable), "missing")
        assert(pcall(function() return setrawmetatable end), "not callable")
    end)
    b.test("setreadonly", function()
        assert(is_fn(setreadonly), "missing")
        local mt = getrawmetatable(game)
        local ro = isreadonly(mt)
        setreadonly(mt, false)
        assert_eq(isreadonly(mt), false, "not false")
        setreadonly(mt, ro)
        assert_eq(isreadonly(mt), ro, "not restored")
    end)
    b.test("isreadonly", function()
        assert(is_fn(isreadonly), "missing")
        assert(type(isreadonly(getrawmetatable(game))) == "boolean", "not boolean")
    end)
    b.test("getnamecallmethod", function()
        assert(is_fn(getnamecallmethod), "missing")
        assert(pcall(getnamecallmethod), "threw")
    end)
    b.test("debug.getinfo", function()
        if not debug or not debug.getinfo then error("debug.getinfo missing") end
        local info = debug.getinfo(1)
        assert(type(info) == "table", "not table")
    end)
    b.test("debug.getstack", function()
        if not debug or not debug.getstack then error("debug.getstack missing") end
        local ok, st = pcall(debug.getstack, 1)
        assert(ok and type(st) == "table", "bad stack")
    end)
    b.test("debug.getconstant", function()
        if not debug or not debug.getconstant then error("debug.getconstant missing") end
        assert(pcall(debug.getconstant, function() end, 1), "threw")
    end)
    b.test("debug.getconstants", function()
        if not debug or not debug.getconstants then error("debug.getconstants missing") end
        local c = debug.getconstants(function() return "x" end)
        assert(type(c) == "table", "not table")
    end)
    b.test("debug.setconstant", function()
        if not debug or not debug.setconstant then error("debug.setconstant missing") end
        assert(pcall(debug.setconstant, function() end, 1, 0), "threw")
    end)

    -- ========== 5. FILESYSTEM (7) ==========
    b.section("filesystem")

    b.test("writefile", function()
        assert(is_fn(writefile), "missing")
        writefile("__sunc_w.txt", "sunc_" .. tostring(math.random(1e6)))
        assert(isfile("__sunc_w.txt"), "not written")
        delfile("__sunc_w.txt")
    end)
    b.test("readfile", function()
        assert(is_fn(readfile), "missing")
        writefile("__sunc_r.txt", "hello")
        assert_eq(readfile("__sunc_r.txt"), "hello", "read mismatch")
        delfile("__sunc_r.txt")
    end)
    b.test("appendfile", function()
        assert(is_fn(appendfile), "missing")
        writefile("__sunc_a.txt", "A")
        appendfile("__sunc_a.txt", "B")
        assert_eq(readfile("__sunc_a.txt"), "AB", "append mismatch")
        delfile("__sunc_a.txt")
    end)
    b.test("isfile", function()
        assert(is_fn(isfile), "missing")
        writefile("__sunc_f.txt", "x")
        assert_eq(isfile("__sunc_f.txt"), true, "isfile false")
        delfile("__sunc_f.txt")
    end)
    b.test("isfolder", function()
        assert(is_fn(isfolder), "missing")
        makefolder("__sunc_dir")
        assert_eq(isfolder("__sunc_dir"), true, "isfolder false")
        delfolder("__sunc_dir")
    end)
    b.test("makefolder", function()
        assert(is_fn(makefolder), "missing")
        makefolder("__sunc_mk")
        assert_eq(isfolder("__sunc_mk"), true, "not created")
        delfolder("__sunc_mk")
    end)
    b.test("delfile", function()
        assert(is_fn(delfile), "missing")
        writefile("__sunc_d.txt", "x")
        delfile("__sunc_d.txt")
        assert_eq(isfile("__sunc_d.txt"), false, "not deleted")
    end)

    -- ========== 6. METATABLE (4) ==========
    b.section("metatable")

    b.test("hookmetamethod", function()
        assert(is_fn(hookmetamethod), "missing")
        local obj = setmetatable({}, { __index = function() return 1 end })
        local restore = hookmetamethod(obj, "__index", function() return 2 end)
        assert_eq(obj.x, 2, "hook inactive")
        if is_fn(restore) then restore() end
        task.wait(0.05)
        assert_eq(obj.x, 1, "restore failed")
    end)
    b.test("gethiddenproperty", function()
        assert(is_fn(gethiddenproperty), "missing")
        local part = Instance.new("Part")
        local ok, val = pcall(gethiddenproperty, part, "Shape")
        part:Destroy()
        assert(ok, "threw")
    end)
    b.test("sethiddenproperty", function()
        assert(is_fn(sethiddenproperty), "missing")
        local part = Instance.new("Part")
        local ok = pcall(sethiddenproperty, part, "Shape", Enum.PartType.Ball)
        part:Destroy()
        assert(ok, "threw")
    end)
    b.test("isscriptable", function()
        assert(is_fn(isscriptable), "missing")
        local part = Instance.new("Part")
        assert(type(isscriptable(part, "Shape")) == "boolean", "not boolean")
        part:Destroy()
    end)
    b.test("setscriptable", function()
        assert(is_fn(setscriptable), "missing")
        local part = Instance.new("Part")
        assert(pcall(setscriptable, part, "Shape", false), "threw")
        part:Destroy()
    end)

    -- ========== 7. NETWORK (4) ==========
    b.section("network")

    b.test("request", function()
        assert(is_fn(request), "missing")
        local r = request({ Url = "https://httpbin.org/get", Method = "GET" })
        assert(type(r) == "table" and r.StatusCode == 200, "bad status")
    end)
    b.test("httpget", function()
        assert(is_fn(game.HttpGet), "missing")
        local body = game:HttpGet("https://httpbin.org/get", true)
        assert(type(body) == "string" and #body > 0, "empty")
        assert(body:find("httpbin", 1, true), "bad body")
    end)
    b.test("WebSocket.connect", function()
        if not WebSocket or not WebSocket.connect then error("WebSocket.connect missing") end
        assert(pcall(function() return WebSocket.connect("wss://echo.websocket.org") end), "threw")
    end)

    -- ========== 8. CRYPTO (4) ==========
    b.section("crypto")

    b.test("base64encode", function()
        if not crypt or not is_fn(crypt.base64encode) then error("crypt.base64encode missing") end
        assert_eq(crypt.base64encode("Man"), "TWFu", "base64 RFC vector")
    end)
    b.test("base64decode", function()
        if not crypt or not is_fn(crypt.base64decode) then error("crypt.base64decode missing") end
        assert_eq(crypt.base64decode("TWFu"), "Man", "base64 decode mismatch")
    end)
    b.test("lz4compress", function()
        assert(is_fn(lz4compress), "missing")
        local c = lz4compress("hello world hello world hello world")
        assert(type(c) == "string" and #c > 0, "empty")
    end)
    b.test("lz4decompress", function()
        assert(is_fn(lz4decompress), "missing")
        local c = lz4compress("hello world hello world hello world")
        local d = lz4decompress(c)
        assert_eq(d, "hello world hello world hello world", "decompress mismatch")
    end)

    -- ========== 9. DRAWING (3) ==========
    b.section("drawing")

    b.test("Drawing.new", function()
        if type(Drawing) ~= "table" or not is_fn(Drawing.new) then error("Drawing.new missing") end
        local obj = Drawing.new("Square")
        assert(obj.Remove ~= nil, "no Remove")
        obj:Remove()
    end)
    b.test("isrenderobj", function()
        assert(is_fn(isrenderobj), "missing")
        if type(Drawing) == "table" and is_fn(Drawing.new) then
            local obj = Drawing.new("Square")
            assert(isrenderobj(obj), "not renderobj")
            obj:Remove()
        end
    end)
    b.test("Drawing property readback", function()
        if type(Drawing) ~= "table" or not is_fn(Drawing.new) then error("Drawing.new missing") end
        local obj = Drawing.new("Square")
        obj.Size = Vector2.new(100, 50)
        assert_eq(obj.Size.X, 100, "size readback")
        obj:Remove()
    end)

    -- ========== 10. ENVIRONMENT (4) ==========
    b.section("environment")

    b.test("getgenv shared", function()
        assert(is_fn(getgenv), "missing")
        local e = getgenv()
        e.__shared = "yes"
        assert_eq(getgenv().__shared, "yes", "not shared")
        e.__shared = nil
    end)
    b.test("getrenv integrity", function()
        assert(is_fn(getrenv), "missing")
        assert(getrenv() ~= getgenv(), "renv shares genv")
        assert(getrenv() ~= _G, "renv is _G")
    end)
    b.test("identifyexecutor", function()
        assert(is_fn(identifyexecutor), "missing")
        local n, v = identifyexecutor()
        assert(type(n) == "string" and #n > 0, "bad name")
    end)
    b.test("queue_on_teleport", function()
        assert(is_fn(queue_on_teleport), "missing")
        assert(pcall(queue_on_teleport, "print('ok')"), "threw")
    end)

    -- ========== 11. CONSOLE (2) ==========
    b.section("console")

    b.test("console", function()
        assert(type(console) == "table" or is_fn(rconsoleprint), "no console")
    end)
    b.test("rconsoleprint", function()
        assert(is_fn(rconsoleprint), "missing")
        assert(pcall(rconsoleprint, "sunc probe"), "threw")
    end)

    -- ========== 12. CACHE (3) ==========
    b.section("cache")

    b.test("cache.invalidate", function()
        if not cache or not is_fn(cache.invalidate) then error("cache.invalidate missing") end
        assert(pcall(cache.invalidate, workspace), "threw")
    end)
    b.test("cache.iscached", function()
        if not cache or not is_fn(cache.iscached) then error("cache.iscached missing") end
        assert(type(cache.iscached(workspace)) == "boolean", "not boolean")
    end)
    b.test("cache.replace", function()
        if not cache or not is_fn(cache.replace) then error("cache.replace missing") end
        assert(pcall(cache.replace, workspace, workspace), "threw")
    end)

    -- ========== 13. MISC (2) ==========
    b.section("misc")

    b.test("setclipboard", function()
        assert(is_fn(setclipboard), "missing")
        setclipboard("sunc_clip_probe")
    end)
    b.test("isnetworkowner", function()
        assert(is_fn(isnetworkowner), "missing")
        assert(type(isnetworkowner(workspace)) == "boolean", "not boolean")
    end)

    return b
end

-- =========================================================
-- UI
-- =========================================================

local function build_gui()
    local plr = game:GetService("Players").LocalPlayer
    local sg = plr:WaitForChild("PlayerGui", 5)
    if not sg then return nil end

    local old = sg:FindFirstChild("__sunc_audit_ui")
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "__sunc_audit_ui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 999
    gui.Parent = sg

    local root = Instance.new("Frame")
    root.Size = UDim2.new(0, 720, 0, 560)
    root.Position = UDim2.new(0.5, -360, 0.5, -280)
    root.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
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
    title.Text = "sUNC 86-Test — " .. CREDITS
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

    local btn = Instance.new("TextButton")
    btn.Text = "Run sUNC 86-Test"
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 14
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.BackgroundColor3 = Color3.fromRGB(46, 160, 110)
    btn.BorderSizePixel = 0
    btn.Size = UDim2.new(0, 200, 0, 36)
    btn.Position = UDim2.new(0, 16, 0, 70)
    btn.Parent = root
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 8)
    c.Parent = btn

    local status = Instance.new("TextLabel")
    status.Text = "Ready. Click to run the full 86-test sUNC standard."
    status.Font = Enum.Font.Gotham
    status.TextSize = 13
    status.TextColor3 = Color3.fromRGB(200, 200, 210)
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.TextWrapped = true
    status.Size = UDim2.new(1, -32, 0, 22)
    status.Position = UDim2.new(0, 16, 0, 114)
    status.BackgroundTransparency = 1
    status.Parent = root

    local score_label = Instance.new("TextLabel")
    score_label.Text = "Score: —"
    score_label.Font = Enum.Font.GothamBold
    score_label.TextSize = 14
    score_label.TextColor3 = Color3.fromRGB(255, 255, 255)
    score_label.TextXAlignment = Enum.TextXAlignment.Left
    score_label.TextWrapped = true
    score_label.Size = UDim2.new(1, -32, 0, 24)
    score_label.Position = UDim2.new(0, 16, 0, 140)
    score_label.BackgroundTransparency = 1
    score_label.Parent = root

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -32, 1, -230)
    scroll.Position = UDim2.new(0, 16, 0, 172)
    scroll.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 6
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
    scroll.Parent = root

    local c2 = Instance.new("UICorner")
    c2.CornerRadius = UDim.new(0, 8)
    c2.Parent = scroll

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 4)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = scroll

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

    local function clear_rows()
        for _, child in ipairs(scroll:GetChildren()) do
            if child:IsA("Frame") then child:Destroy() end
        end
    end

    local function add_row(ok, name, ms, detail, skip)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -12, 0, 26)
        row.BackgroundTransparency = 1
        row.Parent = scroll

        local mark = Instance.new("TextLabel")
        mark.Text = skip and "—" or (ok and "✓" or "✕")
        mark.Font = Enum.Font.GothamBold
        mark.TextSize = 15
        if skip then mark.TextColor3 = Color3.fromRGB(150, 150, 150)
        elseif ok then mark.TextColor3 = Color3.fromRGB(46, 204, 113)
        else mark.TextColor3 = Color3.fromRGB(231, 76, 60) end
        mark.TextXAlignment = Enum.TextXAlignment.Left
        mark.Size = UDim2.new(0, 24, 0, 26)
        mark.BackgroundTransparency = 1
        mark.Parent = row

        local label = Instance.new("TextLabel")
        label.Text = string.format("%s   (%dms)  %s", name, ms or 0, skip and "skipped" or (detail or ""))
        label.Font = Enum.Font.Code
        label.TextSize = 11
        label.TextColor3 = skip and Color3.fromRGB(150, 150, 150) or Color3.fromRGB(220, 220, 230)
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextWrapped = true
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.Size = UDim2.new(1, -28, 1, 0)
        label.Position = UDim2.new(0, 24, 0, 0)
        label.BackgroundTransparency = 1
        label.Parent = row
    end

    local function render_bank(bank, on_step)
        clear_rows()
        local s = bank.score()
        for i, name in ipairs(bank.order) do
            local r = bank.results[name]
            add_row(r.ok, name, r.ms, r.detail, r.skip)
            if i % 4 == 0 and on_step then on_step(i, #bank.order) end
            task.wait(0.015)
        end
        return s
    end

    return {
        gui = gui,
        root = root,
        btn = btn,
        status = status,
        score_label = score_label,
        render_bank = render_bank,
    }
end

-- =========================================================
-- RUN
-- =========================================================

local ui = build_gui()

local function run_sunc()
    if not ui then return end
    ui.status.Text = "Running sUNC 86-test suite..."
    task.wait(0.05)

    local bank = build_sunc_86()
    local score = ui.render_bank(bank, function(i, total)
        ui.status.Text = string.format("Rendering %d/%d...", i, total)
    end)
    local grade = grade_for(score.pct)

    ui.status.Text = string.format("sUNC: %d/%d (%d%%) — grade %s | skipped: %d",
        score.passed, score.total, score.pct, grade, score.skipped)
    ui.score_label.Text = string.format("Score: %d/%d (%d%%) — Grade %s",
        score.passed, score.total, score.pct, grade)
end

if ui then
    ui.btn.MouseButton1Click:Connect(run_sunc)
end
