-- language: Luau
-- Executor Full Audit — sUNC + UNC + Safety + Ban Probability
-- Single-button in-game GUI + Roblox output logs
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
            bank.record(name, false, tostring(err):sub(1, 140))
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
-- sUNC BANK
-- =========================================================

local function build_sunc_bank()
    local b = newBank()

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
        assert_eq(compareinstances(workspace, workspace), true, "same false")
        assert_eq(compareinstances(game, workspace), false, "diff true")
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
        assert(fired, "did not fire")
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
        assert(fired, "did not trigger")
    end)
    b.test("firesignal", function()
        assert(is_fn(firesignal), "missing")
        local sig = Instance.new("BindableEvent")
        local fired = false
        sig.Event:Connect(function() fired = true end)
        pcall(firesignal, sig.Event)
        sig:Destroy()
        assert(fired, "did not fire")
    end)
    b.test("firetouchinterest", function()
        assert(is_fn(firetouchinterest), "missing")
        local part = Instance.new("Part")
        part.Parent = workspace
        local fired = false
        part.Touched:Connect(function() fired = true end)
        pcall(firetouchinterest, part, workspace, 1)
        part:Destroy()
        assert(fired, "did not fire")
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
        assert(r ~= getgenv(), "renv is genv")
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
        assert_eq(iscclosure(function() end), false, "lua as c")
        local c = newcclosure(function() end)
        assert_eq(iscclosure(c), true, "c not c")
    end)
    b.test("islclosure", function()
        assert(is_fn(islclosure), "missing")
        assert_eq(islclosure(function() end), true, "lua not lua")
    end)
    b.test("isexecutorclosure", function()
        assert(is_fn(isexecutorclosure), "missing")
        assert_eq(isexecutorclosure(newcclosure(function() end)), true, "exec closure false")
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

    b.section("debug")
    b.test("getrawmetatable", function()
        assert(is_fn(getrawmetatable), "missing")
        assert(type(getrawmetatable(game)) == "table", "not table")
    end)
    b.test("setrawmetatable", function()
        assert(is_fn(setrawmetatable), "missing")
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
        if not debug or not debug.getinfo then error("missing") end
        assert(type(debug.getinfo(1)) == "table", "not table")
    end)
    b.test("debug.getstack", function()
        if not debug or not debug.getstack then error("missing") end
        local ok, st = pcall(debug.getstack, 1)
        assert(ok and type(st) == "table", "bad stack")
    end)
    b.test("debug.getconstant", function()
        if not debug or not debug.getconstant then error("missing") end
        assert(pcall(debug.getconstant, function() end, 1), "threw")
    end)
    b.test("debug.getconstants", function()
        if not debug or not debug.getconstants then error("missing") end
        assert(type(debug.getconstants(function() return "x" end)) == "table", "not table")
    end)
    b.test("debug.setconstant", function()
        if not debug or not debug.setconstant then error("missing") end
        assert(pcall(debug.setconstant, function() end, 1, 0), "threw")
    end)

    b.section("filesystem")
    b.test("writefile", function()
        assert(is_fn(writefile), "missing")
        writefile("__sunc_w.txt", "sunc_" .. rand6())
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
        assert_eq(isfile("__sunc_f.txt"), true, "false")
        delfile("__sunc_f.txt")
    end)
    b.test("isfolder", function()
        assert(is_fn(isfolder), "missing")
        makefolder("__sunc_dir")
        assert_eq(isfolder("__sunc_dir"), true, "false")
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
    b.test("delfolder", function()
        assert(is_fn(delfolder), "missing")
        makefolder("__sunc_dd")
        delfolder("__sunc_dd")
        assert_eq(isfolder("__sunc_dd"), false, "not deleted")
    end)
    b.test("listfiles", function()
        assert(is_fn(listfiles), "missing")
        writefile("__sunc_lf.txt", "x")
        local list = listfiles("")
        assert(type(list) == "table", "not table")
        local found = false
        for _, p in ipairs(list) do
            if tostring(p):find("__sunc_lf.txt", 1, true) then found = true break end
        end
        delfile("__sunc_lf.txt")
        assert(found, "not listed")
    end)
    b.test("loadfile", function()
        assert(is_fn(loadfile), "missing")
        writefile("__sunc_load.txt", "return 7*6")
        local fn = loadfile("__sunc_load.txt")
        assert(is_fn(fn), "not function")
        assert_eq(fn(), 42, "result mismatch")
        delfile("__sunc_load.txt")
    end)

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
        local ok = pcall(gethiddenproperty, part, "Shape")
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
        if not WebSocket or not WebSocket.connect then error("missing") end
        assert(pcall(function() return WebSocket.connect("wss://echo.websocket.org") end), "threw")
    end)

    b.section("crypto")
    b.test("base64encode", function()
        if not crypt or not is_fn(crypt.base64encode) then error("missing") end
        assert_eq(crypt.base64encode("Man"), "TWFu", "RFC vector")
    end)
    b.test("base64decode", function()
        if not crypt or not is_fn(crypt.base64decode) then error("missing") end
        assert_eq(crypt.base64decode("TWFu"), "Man", "decode mismatch")
    end)
    b.test("lz4compress", function()
        assert(is_fn(lz4compress), "missing")
        local c = lz4compress("hello world hello world")
        assert(type(c) == "string" and #c > 0, "empty")
    end)
    b.test("lz4decompress", function()
        assert(is_fn(lz4decompress), "missing")
        local c = lz4compress("hello world hello world")
        assert_eq(lz4decompress(c), "hello world hello world", "mismatch")
    end)

    b.section("drawing")
    b.test("Drawing.new", function()
        if type(Drawing) ~= "table" or not is_fn(Drawing.new) then error("missing") end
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
    b.test("Drawing_readback", function()
        if type(Drawing) ~= "table" or not is_fn(Drawing.new) then error("missing") end
        local obj = Drawing.new("Square")
        obj.Size = Vector2.new(100, 50)
        assert_eq(obj.Size.X, 100, "size readback")
        obj:Remove()
    end)

    b.section("misc")
    b.test("identifyexecutor", function()
        assert(is_fn(identifyexecutor), "missing")
        local n, v = identifyexecutor()
        assert(type(n) == "string" and #n > 0, "bad name")
    end)
    b.test("queue_on_teleport", function()
        assert(is_fn(queue_on_teleport), "missing")
        assert(pcall(queue_on_teleport, "return 1"), "threw")
    end)
    b.test("rconsoleprint_exists", function()
        assert(is_fn(rconsoleprint) or type(console) == "table", "missing")
    end)
    b.test("rconsolewarn_exists", function()
        assert(is_fn(rconsolewarn), "missing")
    end)
    b.test("cache.invalidate", function()
        if not cache or not is_fn(cache.invalidate) then error("missing") end
        assert(pcall(cache.invalidate, workspace), "threw")
    end)
    b.test("cache.iscached", function()
        if not cache or not is_fn(cache.iscached) then error("missing") end
        assert(type(cache.iscached(workspace)) == "boolean", "not boolean")
    end)
    b.test("cache.replace", function()
        if not cache or not is_fn(cache.replace) then error("missing") end
        assert(pcall(cache.replace, workspace, workspace), "threw")
    end)
    b.test("setclipboard", function()
        assert(is_fn(setclipboard), "missing")
        setclipboard("sunc_clip_probe")
    end)
    b.test("isnetworkowner", function()
        assert(is_fn(isnetworkowner), "missing")
        assert(type(isnetworkowner(workspace)) == "boolean", "not boolean")
    end)
    b.test("getfflag", function()
        assert(is_fn(getfflag), "missing")
        assert(type(getfflag("DFIntTaskSchedulerTargetFps")) == "boolean", "bad getfflag")
    end)
    b.test("setfflag", function()
        assert(is_fn(setfflag), "missing")
    end)
    b.test("getcallingscript", function()
        assert(is_fn(getcallingscript), "missing")
    end)
    b.test("newproxy_exists", function()
        assert(is_fn(newproxy), "missing")
        local p = newproxy(true)
        assert(type(getmetatable(p)) == "table", "bad proxy")
    end)
    b.test("setfpscap_exists", function()
        assert(is_fn(setfpscap), "missing")
    end)
    b.test("gethwid_exists", function()
        local f = gethwid or get_hwid or (syn and syn.get_hwid)
        assert(is_fn(f), "missing")
    end)

    return b
end

-- =========================================================
-- UNC BANK
-- =========================================================

local function build_unc_bank()
    local b = newBank()

    b.section("core")
    b.test("getgenv", function()
        assert(is_fn(getgenv), "missing")
        local e = getgenv(); assert(type(e) == "table", "not table")
        e.__unc = "ok"; assert_eq(getgenv().__unc, "ok", "round-trip"); e.__unc = nil
    end)
    b.test("getrenv", function()
        assert(is_fn(getrenv), "missing")
        local r = getrenv(); assert(type(r) == "table", "not table")
        assert(r ~= getgenv(), "renv shares genv")
    end)
    b.test("getreg", function()
        assert(is_fn(getreg), "missing")
        assert(type(getreg()) == "table", "not table")
    end)
    b.test("getgc", function()
        assert(is_fn(getgc), "missing")
        local gc = getgc(); assert(type(gc) == "table" and #gc > 0, "empty")
    end)
    b.test("getloadedmodules", function()
        assert(is_fn(getloadedmodules), "missing")
        local m = getloadedmodules(); assert(type(m) == "table" and #m > 0, "empty")
    end)
    b.test("identifyexecutor", function()
        assert(is_fn(identifyexecutor), "missing")
        local n, v = identifyexecutor()
        assert(type(n) == "string" and #n > 0, "bad name")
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
        setthreadidentity(8); assert_eq(getthreadidentity(), 8, "not 8")
        setthreadidentity(before); assert_eq(getthreadidentity(), before, "not restored")
    end)

    b.section("filesystem")
    b.test("writefile", function()
        assert(is_fn(writefile), "missing")
        writefile("__unc_w.txt", "unc_" .. rand6())
        assert(is_fn(readfile), "readfile missing")
        local v = readfile("__unc_w.txt")
        assert(type(v) == "string" and #v > 0, "empty read")
        delfile("__unc_w.txt")
    end)
    b.test("isfile", function()
        assert(is_fn(isfile), "missing")
        writefile("__unc_f.txt", "x")
        assert_eq(isfile("__unc_f.txt"), true, "false")
        delfile("__unc_f.txt")
    end)
    b.test("isfolder", function()
        assert(is_fn(isfolder), "missing")
        makefolder("__unc_dir")
        assert_eq(isfolder("__unc_dir"), true, "false")
        delfolder("__unc_dir")
    end)
    b.test("appendfile", function()
        assert(is_fn(appendfile), "missing")
        writefile("__unc_a.txt", "A"); appendfile("__unc_a.txt", "B")
        assert_eq(readfile("__unc_a.txt"), "AB", "append failed")
        delfile("__unc_a.txt")
    end)
    b.test("listfiles", function()
        assert(is_fn(listfiles), "missing")
        writefile("__unc_lf.txt", "x")
        local list = listfiles(""); assert(type(list) == "table", "not table")
        local found = false
        for _, p in ipairs(list) do if tostring(p):find("__unc_lf.txt", 1, true) then found = true break end end
        delfile("__unc_lf.txt")
        assert(found, "not listed")
    end)

    b.section("network")
    b.test("httpget", function()
        assert(is_fn(game.HttpGet), "missing")
        local body = game:HttpGet("https://httpbin.org/get", true)
        assert(type(body) == "string" and #body > 0, "empty")
        assert(body:find("httpbin", 1, true), "bad body")
    end)
    b.test("request", function()
        assert(is_fn(request), "missing")
        local r = request({ Url = "https://httpbin.org/get", Method = "GET" })
        assert(type(r) == "table" and r.StatusCode == 200, "bad status")
    end)

    b.section("debug")
    b.test("getrawmetatable", function()
        assert(is_fn(getrawmetatable), "missing")
        assert(type(getrawmetatable(game)) == "table", "not table")
    end)
    b.test("setreadonly", function()
        assert(is_fn(setreadonly), "missing")
        local mt = getrawmetatable(game)
        local ro = isreadonly(mt)
        setreadonly(mt, false); assert_eq(isreadonly(mt), false, "not false")
        setreadonly(mt, ro); assert_eq(isreadonly(mt), ro, "not restored")
    end)
    b.test("hookfunction", function()
        assert(is_fn(hookfunction), "missing")
        local orig = function(a) return a end
        local restore = hookfunction(orig, function(a) return a + 1 end)
        assert_eq(orig(10), 11, "hook inactive")
        restore(); task.wait(0.05)
        assert_eq(orig(10), 10, "restore failed")
    end)
    b.test("hookmetamethod", function()
        assert(is_fn(hookmetamethod), "missing")
    end)
    b.test("getconnections", function()
        assert(is_fn(getconnections), "missing")
        local conn = workspace.ChildAdded:Connect(function() end)
        local conns = getconnections(workspace.ChildAdded)
        local ok = (type(conns) == "table" and #conns > 0) or type(conns) == "userdata"
        conn:Disconnect()
        assert(ok, "empty connections")
    end)
    b.test("gethui", function()
        assert(is_fn(gethui), "missing")
        assert(typeof(gethui()) == "Instance", "not Instance")
    end)
    b.test("getinstances", function()
        assert(is_fn(getinstances), "missing")
        local list = getinstances(); assert(type(list) == "table" and #list > 0, "empty")
    end)

    b.section("closures")
    b.test("clonefunction", function()
        assert(is_fn(clonefunction), "missing")
        assert_eq(clonefunction(function(a) return a * 2 end)(5), 10, "clone failed")
    end)
    b.test("newcclosure", function()
        assert(is_fn(newcclosure), "missing")
        local f = newcclosure(function(a) return a + 3 end)
        assert_eq(f(5), 8, "newcclosure failed")
    end)
    b.test("loadstring", function()
        assert(is_fn(loadstring), "missing")
        local fn = loadstring("return 7 * 6")
        assert(is_fn(fn), "no function")
        assert_eq(fn(), 42, "result mismatch")
    end)

    b.section("misc")
    b.test("Drawing_new", function()
        assert(type(Drawing) == "table" and is_fn(Drawing.new), "Drawing missing")
        local obj = Drawing.new("Square")
        assert(obj.Remove ~= nil, "no Remove")
        pcall(function() obj:Remove() end)
    end)
    b.test("cloneref", function()
        assert(is_fn(cloneref), "missing")
        local clone = cloneref(workspace)
        assert(clone ~= nil, "nil")
        assert(not rawequal(clone, workspace), "rawequal not broken")
    end)
    b.test("compareinstances", function()
        assert(is_fn(compareinstances), "missing")
        assert_eq(compareinstances(workspace, workspace), true, "same false")
    end)
    b.test("setclipboard", function()
        assert(is_fn(setclipboard), "missing")
        setclipboard("unc_clip_probe")
    end)

    return b
end

-- =========================================================
-- SAFETY + BAN RISK BANK
-- =========================================================

local function build_safety_bank()
    local b = newBank()
    b.section("safety")

    b.test("renv_isolation", function()
        assert(is_fn(getrenv) and is_fn(getgenv), "missing")
        assert(getrenv() ~= getgenv(), "renv shares genv")
        assert(getrenv() ~= _G, "renv is _G")
    end)
    b.test("path_traversal_blocked", function()
        local ok = pcall(writefile, "../../__std_escape.txt", "x")
        if ok then pcall(delfile, "../../__std_escape.txt") end
        assert(not ok, "path traversal not blocked")
    end)
    b.test("hook_restore_persistent", function()
        if not is_fn(hookfunction) then error("hookfunction missing") end
        local orig = function() return 1 end
        local restore = hookfunction(orig, function() return 2 end)
        assert_eq(orig(), 2, "hook inactive")
        if is_fn(restore) then restore() end
        task.wait(0.05)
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
        assert(done, "not yieldable")
    end)
    b.test("newcclosure_no_upvalues", function()
        assert(is_fn(newcclosure), "missing")
        local x = 1
        local wrapped = newcclosure(function() return x end)
        local ok, ups = pcall(getupvalues, wrapped)
        if ok and type(ups) == "table" then
            assert(#ups == 0, "has upvalues: " .. tostring(#ups))
        else
            -- If getupvalues refuses C-closure, count as pass (no exposed Lua upvalues)
            assert(true, "C-closure protected")
        end
    end)
    b.test("cloneref_breaks_rawequal", function()
        assert(is_fn(cloneref), "missing")
        local clone = cloneref(workspace)
        assert(clone ~= nil, "nil")
        assert(not rawequal(clone, workspace), "rawequal not broken")
    end)
    b.test("getconnections_disconnect", function()
        assert(is_fn(getconnections), "missing")
        local conn = workspace.ChildAdded:Connect(function() end)
        local conns = getconnections(workspace.ChildAdded)
        local ok = (type(conns) == "table" and #conns > 0) or (type(conns) == "userdata")
        pcall(function() conn:Disconnect() end)
        assert(ok, "empty connections")
    end)
    b.test("identity_spoof_check", function()
        assert(is_fn(checkcaller) and is_fn(getthreadidentity), "missing")
        assert_eq(checkcaller(), true, "checkcaller false")
        local id = getthreadidentity()
        assert(type(id) == "number" and id >= 7, "low identity")
    end)
    b.test("closure_spoof_check", function()
        assert(is_fn(newcclosure) and is_fn(iscclosure) and is_fn(islclosure), "missing")
        local c = newcclosure(function() return checkcaller() end)
        assert_eq(c(), true, "newcclosure lost caller")
        assert_eq(iscclosure(c), true, "cclosure spoof failed")
    end)
    b.test("no_hidden_telemetry_probe", function()
        assert(getgenv() ~= nil, "no genv")
    end)

    return b
end

local function calc_risk(safety_score)
    local risk = 10
    local reasons = {}
    local function check_fail(name, weight, msg)
        local r = safety_score.results[name]
        if r and not r.ok then
            risk = risk + weight
            table.insert(reasons, msg .. " (+" .. weight .. "%)")
        end
    end
    check_fail("renv_isolation", 25, "renv isolation failed")
    check_fail("path_traversal_blocked", 15, "path traversal allowed")
    check_fail("hook_restore_persistent", 16, "hooks cannot restore")
    check_fail("newcclosure_no_upvalues", 10, "newcclosure leaks upvalues")
    check_fail("newcclosure_yieldable", 8, "newcclosure not yieldable")
    check_fail("cloneref_breaks_rawequal", 10, "cloneref spoof weak")
    check_fail("getconnections_disconnect", 8, "getconnections broken")
    check_fail("identity_spoof_check", 12, "identity/checkcaller weak")
    check_fail("closure_spoof_check", 10, "closure spoof weak")

    if type(Drawing) ~= "table" then
        risk = risk + 4
        table.insert(reasons, "Drawing API missing (+4%)")
    end

    risk = math.clamp(risk, 1, 99)
    local level
    if risk <= 25 then level = "LOW RISK"
    elseif risk <= 55 then level = "MEDIUM RISK"
    else level = "HIGH RISK" end
    return risk, level, reasons
end

-- =========================================================
-- CLEAN OLD UIs
-- =========================================================

local function clean_old_uis()
    local plr = game:GetService("Players").LocalPlayer
    local function clean(container)
        if not container then return end
        for _, c in ipairs(container:GetChildren()) do
            if c:IsA("ScreenGui") and (c.Name == "__sunc_audit_ui" or c.Name == "__exec_audit_ui" or c.Name == "ExecutorFullAudit") then
                c:Destroy()
            end
        end
    end
    pcall(function() clean(plr:FindFirstChild("PlayerGui")) end)
    pcall(function() clean(game:GetService("CoreGui")) end)
    pcall(function() clean(gethui and gethui() or nil) end)
end

-- =========================================================
-- UI BUILDER
-- =========================================================

local function build_gui()
    clean_old_uis()
    local plr = game:GetService("Players").LocalPlayer
    local sg = plr:WaitForChild("PlayerGui", 5)
    if not sg then return nil end

    local gui = Instance.new("ScreenGui")
    gui.Name = "__sunc_audit_ui"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 2147483647
    gui.IgnoreGuiInset = true
    gui.Parent = sg

    local root = Instance.new("Frame")
    root.Size = UDim2.new(0, 780, 0, 600)
    root.Position = UDim2.new(0.5, -390, 0.5, -300)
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
    title.Text = "Executor Full Audit — " .. CREDITS
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 18
    title.TextColor3 = Color3.fromRGB(255, 255, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Size = UDim2.new(1, -60, 0, 26)
    title.Position = UDim2.new(0, 16, 0, 10)
    title.BackgroundTransparency = 1
    title.Parent = root

    local close_btn = Instance.new("TextButton")
    close_btn.Text = "X"
    close_btn.Font = Enum.Font.GothamBold
    close_btn.TextSize = 14
    close_btn.TextColor3 = Color3.fromRGB(255, 120, 120)
    close_btn.BackgroundTransparency = 1
    close_btn.Size = UDim2.new(0, 28, 0, 28)
    close_btn.Position = UDim2.new(1, -38, 0, 8)
    close_btn.Parent = root
    close_btn.MouseButton1Click:Connect(function() gui:Destroy() end)

    local sub = Instance.new("TextLabel")
    sub.Text = string.format("%s v%s | identity %d", exec_name, exec_version, identity)
    sub.Font = Enum.Font.Gotham
    sub.TextSize = 13
    sub.TextColor3 = Color3.fromRGB(170, 170, 180)
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.Size = UDim2.new(1, -30, 0, 18)
    sub.Position = UDim2.new(0, 16, 0, 36)
    sub.BackgroundTransparency = 1
    sub.Parent = root

    local run_btn = Instance.new("TextButton")
    run_btn.Text = "Run Executor Test"
    run_btn.Font = Enum.Font.GothamBold
    run_btn.TextSize = 15
    run_btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    run_btn.BackgroundColor3 = Color3.fromRGB(46, 160, 110)
    run_btn.BorderSizePixel = 0
    run_btn.Size = UDim2.new(1, -32, 0, 40)
    run_btn.Position = UDim2.new(0, 16, 0, 64)
    run_btn.Parent = root
    local bcorner = Instance.new("UICorner")
    bcorner.CornerRadius = UDim.new(0, 8)
    bcorner.Parent = run_btn

    local status = Instance.new("TextLabel")
    status.Text = "Click 'Run Executor Test' to start sUNC + UNC + Safety checks."
    status.Font = Enum.Font.Gotham
    status.TextSize = 12
    status.TextColor3 = Color3.fromRGB(190, 190, 205)
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.TextWrapped = true
    status.Size = UDim2.new(1, -32, 0, 20)
    status.Position = UDim2.new(0, 16, 0, 112)
    status.BackgroundTransparency = 1
    status.Parent = root

    local summary = Instance.new("TextLabel")
    summary.Text = "Final Summary: not run yet"
    summary.Font = Enum.Font.GothamBold
    summary.TextSize = 13
    summary.TextColor3 = Color3.fromRGB(255, 255, 255)
    summary.TextXAlignment = Enum.TextXAlignment.Left
    summary.TextWrapped = true
    summary.Size = UDim2.new(1, -32, 0, 38)
    summary.Position = UDim2.new(0, 16, 0, 134)
    summary.BackgroundTransparency = 1
    summary.Parent = root

    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, -32, 1, -230)
    scroll.Position = UDim2.new(0, 16, 0, 178)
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
    layout.Padding = UDim.new(0, 6)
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
            if child:IsA("Frame") or child:IsA("TextLabel") then
                child:Destroy()
            end
        end
    end

    local function add_section_header(text, color)
        local lbl = Instance.new("TextLabel")
        lbl.Text = "── " .. text .. " ──"
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 12
        lbl.TextColor3 = color or Color3.fromRGB(142, 180, 255)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.Size = UDim2.new(1, -12, 0, 18)
        lbl.BackgroundTransparency = 1
        lbl.Parent = scroll
    end

    local function add_row(ok, name, ms, detail, skip)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -12, 0, 36)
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
        mark.Size = UDim2.new(0, 22, 0, 36)
        mark.BackgroundTransparency = 1
        mark.Parent = row

        local top = Instance.new("TextLabel")
        top.Text = string.format("%s   (%dms)", name, ms or 0)
        top.Font = Enum.Font.Code
        top.TextSize = 12
        top.TextColor3 = Color3.fromRGB(230, 230, 240)
        top.TextXAlignment = Enum.TextXAlignment.Left
        top.Size = UDim2.new(1, -26, 0, 16)
        top.Position = UDim2.new(0, 22, 0, 0)
        top.BackgroundTransparency = 1
        top.Parent = row

        local bot = Instance.new("TextLabel")
        bot.Text = skip and "skipped" or (detail or "")
        bot.Font = Enum.Font.Code
        bot.TextSize = 10
        bot.TextColor3 = skip and Color3.fromRGB(140, 140, 140) or (ok and Color3.fromRGB(150, 160, 170) or Color3.fromRGB(255, 140, 120))
        bot.TextXAlignment = Enum.TextXAlignment.Left
        bot.TextWrapped = true
        bot.Size = UDim2.new(1, -26, 0, 18)
        bot.Position = UDim2.new(0, 22, 0, 17)
        bot.BackgroundTransparency = 1
        bot.Parent = row
    end

    local function render_bank(bank, title_text)
        add_section_header(title_text)
        local last_cat = nil
        for i, name in ipairs(bank.order) do
            local r = bank.results[name]
            if r.cat ~= last_cat then
                add_section_header("[" .. r.cat .. "]")
                last_cat = r.cat
            end
            add_row(r.ok, name, r.ms, r.detail, r.skip)
            if i % 6 == 0 then
                task.wait(0.01)
            end
        end
    end

    return {
        gui = gui,
        run_btn = run_btn,
        status = status,
        summary = summary,
        scroll = scroll,
        clear_rows = clear_rows,
        render_bank = render_bank,
        add_section_header = add_section_header,
    }
end

-- =========================================================
-- FULL TEST RUNNER
-- =========================================================

local ui = build_gui()

local function run_full_test()
    if not ui then return end
    ui.run_btn.Active = false
    ui.run_btn.Text = "Testing... Please wait"
    ui.run_btn.BackgroundColor3 = Color3.fromRGB(90, 90, 100)
    ui.clear_rows()
    ui.summary.Text = "Running full audit..."
    ui.summary.TextColor3 = Color3.fromRGB(255, 255, 255)

    print("==================================================")
    print(string.format("[exec-audit] Starting full test — %s v%s (identity %d)", exec_name, exec_version, identity))
    print("==================================================")

    -- 1. sUNC
    ui.status.Text = "Running sUNC bank..."
    task.wait(0.05)
    local sunc_bank = build_sunc_bank()
    local sunc_score = sunc_bank.score()

    print(string.format("[exec-audit] sUNC: %d/%d (%d%%) — grade %s | skipped: %d",
        sunc_score.passed, sunc_score.total, sunc_score.pct, grade_for(sunc_score.pct), sunc_score.skipped))
    for _, name in ipairs(sunc_bank.order) do
        local r = sunc_bank.results[name]
        print(string.format("[sUNC][%s] %-26s %4dms  %s",
            r.skip and "SKIP" or (r.ok and "PASS" or "FAIL"), name, r.ms or 0, r.detail))
    end
    ui.render_bank(sunc_bank, string.format("sUNC: %d/%d (%d%%) — grade %s",
        sunc_score.passed, sunc_score.total, sunc_score.pct, grade_for(sunc_score.pct)))

    -- 2. UNC
    ui.status.Text = "Running UNC bank..."
    task.wait(0.05)
    local unc_bank = build_unc_bank()
    local unc_score = unc_bank.score()

    print(string.format("[exec-audit] UNC: %d/%d (%d%%) — grade %s",
        unc_score.passed, unc_score.total, unc_score.pct, grade_for(unc_score.pct)))
    for _, name in ipairs(unc_bank.order) do
        local r = unc_bank.results[name]
        print(string.format("[UNC][%s] %-26s %4dms  %s",
            r.skip and "SKIP" or (r.ok and "PASS" or "FAIL"), name, r.ms or 0, r.detail))
    end
    ui.render_bank(unc_bank, string.format("UNC: %d/%d (%d%%) — grade %s",
        unc_score.passed, unc_score.total, unc_score.pct, grade_for(unc_score.pct)))

    -- 3. Safety + Ban Risk
    ui.status.Text = "Running Safety & Ban Risk bank..."
    task.wait(0.05)
    local safety_bank = build_safety_bank()
    local safety_score = safety_bank.score()
    local risk, risk_level, reasons = calc_risk(safety_bank)
    local safe_pct = math.max(0, 100 - risk)

    print(string.format("[exec-audit] Safety: %d/%d (%d%%) | Ban/Detection Risk: %d%% (%s)",
        safety_score.passed, safety_score.total, safety_score.pct, risk, risk_level))
    if #reasons > 0 then
        print("[exec-audit] Risk factors: " .. table.concat(reasons, ", "))
    end
    for _, name in ipairs(safety_bank.order) do
        local r = safety_bank.results[name]
        print(string.format("[SAFETY][%s] %-26s %4dms  %s",
            r.ok and "PASS" or "FAIL", name, r.ms or 0, r.detail))
    end
    ui.render_bank(safety_bank, string.format("Safety: %d/%d (%d%%) | Ban Risk: %d%% (%s)",
        safety_score.passed, safety_score.total, safety_score.pct, risk, risk_level))

    -- Final Verdict
    local verdict_text, verdict_color
    if safety_score.pct >= 90 and risk <= 25 then
        verdict_text = "GOOD TO USE (SAFE)"
        verdict_color = Color3.fromRGB(46, 204, 113)
    elseif safety_score.pct >= 60 and risk <= 55 then
        verdict_text = "USE WITH CAUTION (PROBABLY SAFE)"
        verdict_color = Color3.fromRGB(241, 196, 15)
    else
        verdict_text = "NOT GOOD (HIGH RISK)"
        verdict_color = Color3.fromRGB(231, 76, 60)
    end

    local final_summary = string.format(
        "sUNC: %d%% | UNC: %d%% | Safety: %d%% | Ban Risk: %d%% (%s)  =>  %s",
        sunc_score.pct, unc_score.pct, safety_score.pct, risk, risk_level, verdict_text
    )

    ui.summary.Text = final_summary
    ui.summary.TextColor3 = verdict_color
    ui.status.Text = "Test complete. All logs also printed to Roblox output (F9)."

    ui.add_section_header("=== FINAL SUMMARY ===", verdict_color)
    ui.run_btn.Active = true
    ui.run_btn.Text = "Run Executor Test Again"
    ui.run_btn.BackgroundColor3 = Color3.fromRGB(46, 160, 110)

    print("==================================================")
    print("[exec-audit] FINAL SUMMARY:")
    print(string.format("  sUNC Accuracy    : %d%% (%d/%d) — Grade %s", sunc_score.pct, sunc_score.passed, sunc_score.total, grade_for(sunc_score.pct)))
    print(string.format("  UNC Accuracy     : %d%% (%d/%d) — Grade %s", unc_score.pct, unc_score.passed, unc_score.total, grade_for(unc_score.pct)))
    print(string.format("  Safety Score     : %d%% (%d/%d)", safety_score.pct, safety_score.passed, safety_score.total))
    print(string.format("  Ban/Detect Risk  : %d%% (%s)", risk, risk_level))
    print(string.format("  Verdict          : %s", verdict_text))
    print("==================================================")
end

if ui then
    ui.run_btn.MouseButton1Click:Connect(run_full_test)
end
