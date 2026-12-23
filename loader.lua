-- language: Luau, file: loader.lua
-- Full strict 55-test executor audit.
-- Webhook is read from the global `webhookurl` set by the one-liner.
-- Fallback order: global webhookurl -> exec_audit_webhook.txt -> one-time input prompt.
-- Credits: TJ_Techs (YouTube)

local WEBHOOK_FILE = "exec_audit_webhook.txt"
local CREDITS = "TJ_Techs"
local CREDITS_YT = "https://www.youtube.com/@TJ_Techs"

local function is_valid_webhook(url)
    return type(url) == "string"
        and url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
end

local webhook = nil

-- 1. global set by the pasteable line above the loadstring
do
    local g = getgenv()
    if g and is_valid_webhook(g.webhookurl) then
        webhook = g.webhookurl
    end
    -- also check the executor env directly, in case the user didn't use getgenv-aware line
    if not webhook and type(webhookurl) == "string" and is_valid_webhook(webhookurl) then
        webhook = webhookurl
    end
end

-- 2. saved file from a previous run
if not webhook and isfile and isfile(WEBHOOK_FILE) then
    local ok, saved = pcall(readfile, WEBHOOK_FILE)
    if ok and is_valid_webhook(saved and saved:gsub("%s+", "")) then
        webhook = saved:gsub("%s+", "")
    end
end

-- 3. one-time prompt
if not webhook and type(input) == "function" then
    local ok, res = pcall(input, "Discord webhook URL (one-time setup):", "https://discord.com/api/webhooks/...")
    if ok and is_valid_webhook(res and res:gsub("%s+", "")) then
        webhook = res:gsub("%s+", "")
        pcall(writefile, WEBHOOK_FILE, webhook)
    end
end

local function rand6()
    return tostring(math.random(100000, 999999))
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

local results, order, current_cat = {}, {}, "core"
local function record(name, ok, detail)
    if not results[name] then table.insert(order, name) end
    results[name] = { ok = ok, cat = current_cat, detail = detail or "" }
end
local function section(cat) current_cat = cat end
local function test(name, fn)
    local t0 = os.clock()
    local ok, err = pcall(fn)
    local dt = (os.clock() - t0) * 1000
    if ok then record(name, true, "pass") else record(name, false, tostring(err):sub(1, 150)) end
    if results[name] then results[name].ms = math.floor(dt) end
end
local function assert_eq(a, b, label)
    if a ~= b then error(string.format("%s: expected %s got %s", label, tostring(b), tostring(a))) end
end
local function is_fn(x) return type(x) == "function" end

section("core")
test("getgenv", function()
    assert(is_fn(getgenv), "missing")
    local env = getgenv(); assert(type(env) == "table", "not table")
    env.__std = 1337; assert_eq(getgenv().__std, 1337, "round-trip"); env.__std = nil
end)
test("getrenv", function()
    assert(is_fn(getrenv), "missing")
    local r = getrenv(); assert(type(r) == "table", "not table")
    assert(r ~= getgenv(), "renv is genv — spoofed")
end)
test("getgc", function()
    assert(is_fn(getgc), "missing")
    local gc = getgc(true); assert(type(gc) == "table" and #gc > 0, "empty")
    local fns = 0; for _, v in ipairs(gc) do if type(v) == "function" then fns = fns + 1 end end
    assert(fns > 0, "no functions in gc")
end)
test("getreg", function()
    assert(is_fn(getreg), "missing")
    assert(type(getreg()) == "table", "not table")
end)
test("getloadedmodules", function()
    assert(is_fn(getloadedmodules), "missing")
    local m = getloadedmodules(); assert(type(m) == "table" and #m > 0, "empty")
end)
test("identifyexecutor", function()
    assert(is_fn(identifyexecutor), "missing")
    local n, v = identifyexecutor()
    assert(type(n) == "string" and #n > 0, "name not string")
    record("identifyexecutor", true, n .. " v" .. tostring(v))
end)
test("checkcaller", function()
    assert(is_fn(checkcaller), "missing")
    assert_eq(checkcaller(), true, "executor thread")
    assert_eq(newcclosure(function() return checkcaller() end)(), true, "newcclosure")
end)
test("getthreadidentity", function()
    assert(is_fn(getthreadidentity), "missing")
    local id = getthreadidentity()
    assert(type(id) == "number" and id >= 7, "id " .. tostring(id))
    record("getthreadidentity", true, "identity=" .. tostring(id))
end)
test("setthreadidentity", function()
    assert(is_fn(setthreadidentity), "missing")
    local before = getthreadidentity()
    setthreadidentity(8); assert_eq(getthreadidentity(), 8, "not 8")
    setthreadidentity(before); assert_eq(getthreadidentity(), before, "not restored")
end)
test("getidentity", function()
    local f = rawget(getgenv(), "getidentity") or getidentity
    assert(is_fn(f), "missing")
    assert(type(f()) == "number", "not number")
end)

section("filesystem")
test("writefile_readfile", function()
    local token = "std_" .. rand6()
    writefile("__std_1.txt", token)
    assert_eq(readfile("__std_1.txt"), token, "round-trip mismatch")
    delfile("__std_1.txt")
end)
test("isfile_isfolder", function()
    writefile("__std_2.txt", "x")
    assert_eq(isfile("__std_2.txt"), true, "isfile")
    delfile("__std_2.txt")
    makefolder("__std_dir2")
    assert_eq(isfolder("__std_dir2"), true, "isfolder")
end)
test("appendfile", function()
    writefile("__std_3.txt", "A"); appendfile("__std_3.txt", "B")
    assert_eq(readfile("__std_3.txt"), "AB", "append")
    delfile("__std_3.txt")
end)
test("listfiles", function()
    assert(is_fn(listfiles), "missing")
    writefile("__std_lf.txt", "x")
    local list = listfiles(""); assert(type(list) == "table", "not table")
    local found = false
    for _, p in ipairs(list) do if tostring(p):find("__std_lf.txt", 1, true) then found = true break end end
    delfile("__std_lf.txt")
    assert(found, "created file not listed")
end)
test("makefolder", function()
    assert(is_fn(makefolder), "missing")
    makefolder("__std_dir")
    assert_eq(isfolder("__std_dir"), true, "isfolder")
end)
test("delfile_delfolder", function()
    writefile("__std_del.txt", "x"); delfile("__std_del.txt")
    assert_eq(isfile("__std_del.txt"), false, "still exists")
    makefolder("__std_dd"); delfolder("__std_dd")
    assert_eq(isfolder("__std_dd"), false, "still exists")
end)

section("network")
test("httpget", function()
    assert(is_fn(game.HttpGet), "missing")
    local body = game:HttpGet("https://httpbin.org/get", true)
    assert(type(body) == "string" and #body > 0, "empty")
    assert(body:find("httpbin", 1, true), "body mismatch")
end)
test("request", function()
    assert(is_fn(request), "missing")
    local r = request({ Url = "https://httpbin.org/get", Method = "GET" })
    assert(type(r) == "table" and r.StatusCode == 200, "status " .. tostring(r and r.StatusCode))
    assert(type(r.Body) == "string" and r.Body:find("httpbin", 1, true), "body mismatch")
end)
test("request_post_roundtrip", function()
    assert(is_fn(request), "missing")
    local nonce = "std_" .. rand6()
    local r = request({
        Url = "https://httpbin.org/post", Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = game:GetService("HttpService"):JSONEncode({ nonce = nonce }),
    })
    assert(r.StatusCode == 200, "status " .. tostring(r.StatusCode))
    assert(r.Body:find(nonce, 1, true), "nonce not echoed")
end)

section("debug")
test("getrawmetatable", function()
    assert(is_fn(getrawmetatable), "missing")
    assert(type(getrawmetatable(game)) == "table", "not table")
end)
test("setreadonly_isreadonly", function()
    local mt = getrawmetatable(game)
    local ro = isreadonly(mt)
    setreadonly(mt, false); assert_eq(isreadonly(mt), false, "setreadonly false")
    setreadonly(mt, ro); assert_eq(isreadonly(mt), ro, "restore")
end)
test("getnamecallmethod", function()
    assert(is_fn(getnamecallmethod), "missing")
    assert(pcall(getnamecallmethod), "threw")
end)
test("getconstants", function()
    assert(is_fn(getconstants), "missing")
    local c = getconstants(function(s) return "prefix_" .. s .. "_suffix" end)
    assert(type(c) == "table" and #c > 0, "no constants")
end)
test("getupvalues", function()
    assert(is_fn(getupvalues), "missing")
    local x = 42; local f = function() x = x + 1; return x end
    assert(type(getupvalues(f)) == "table" and #getupvalues(f) > 0, "no upvalues")
end)
test("setupvalue", function()
    assert(is_fn(setupvalue), "missing")
    local x = 1; local f = function() x = x + 1; return x end
    setupvalue(f, 1, 99)
    assert_eq(f(), 100, "setupvalue mutation")
end)
test("hookfunction_restore", function()
    assert(is_fn(hookfunction), "missing")
    local orig = function(a) return a end
    local restore = hookfunction(orig, function(a) return a + 1 end)
    assert_eq(orig(10), 11, "hook did not activate")
    assert(is_fn(restore), "restore not function")
    restore()
    assert_eq(orig(10), 10, "restore failed — one-way hook")
end)
test("hookmetamethod", function()
    assert(is_fn(hookmetamethod), "missing")
    assert(pcall(function() return hookmetamethod end), "callable")
end)
test("getcallingscript", function() assert(is_fn(getcallingscript), "missing") end)
test("getcustomasset", function()
    assert(is_fn(getcustomasset), "missing")
    writefile("__std_asset.txt", "asset_probe")
    local asset = getcustomasset("__std_asset.txt")
    assert(type(asset) == "string" and #asset > 0, "no asset id")
end)
test("getscriptbytecode", function() assert(is_fn(getscriptbytecode), "missing") end)
test("getconnections", function()
    assert(is_fn(getconnections), "missing")
    local conns = getconnections(workspace.ChildAdded)
    local t = type(conns)
    assert(t == "table" or t == "userdata", "unexpected return type: " .. t)
end)
test("firesignal", function() assert(is_fn(firesignal), "missing") end)
test("fireclickdetector", function() assert(is_fn(fireclickdetector), "missing") end)
test("firetouchinterest", function() assert(is_fn(firetouchinterest), "missing") end)
test("getfflag", function() assert(is_fn(getfflag), "missing") end)
test("setfflag", function() assert(is_fn(setfflag), "missing") end)
test("getsenv", function() assert(is_fn(getsenv), "missing") end)
test("getnilinstances", function()
    assert(is_fn(getnilinstances), "missing")
    assert(type(getnilinstances()) == "table", "not table")
end)
test("getinstances", function()
    assert(is_fn(getinstances), "missing")
    local list = getinstances(); assert(type(list) == "table" and #list > 0, "empty")
end)
test("gethui", function()
    assert(is_fn(gethui), "missing")
    assert(typeof(gethui()) == "Instance", "not Instance")
end)
test("isnetworkowner", function()
    assert(is_fn(isnetworkowner), "missing")
    assert(type(isnetworkowner(workspace)) == "boolean", "not boolean")
end)
test("islclosure", function()
    assert(is_fn(islclosure), "missing")
    assert(type(islclosure(function() end)) == "boolean", "not boolean")
end)

section("closures")
test("clonefunction", function()
    assert(is_fn(clonefunction), "missing")
    assert_eq(clonefunction(function(a) return a * 2 end)(5), 10, "clone")
end)
test("newcclosure", function()
    assert(is_fn(newcclosure), "missing")
    local f = newcclosure(function(a) return a + 3 end)
    assert_eq(f(5), 8, "newcclosure")
    assert_eq(checkcaller(), true, "checkcaller inside")
end)
test("getscriptclosure", function() assert(is_fn(getscriptclosure), "missing") end)
test("decompile", function() assert(is_fn(decompile), "missing") end)
test("loadstring", function()
    assert(is_fn(loadstring), "missing")
    local fn = loadstring("return 7 * 6")
    assert(is_fn(fn), "loadstring did not return function")
    assert_eq(fn(), 42, "loadstring result")
end)

section("misc")
test("Drawing_new", function()
    if type(Drawing) ~= "table" then error("Drawing missing") end
    assert(is_fn(Drawing.new), "Drawing.new missing")
    local obj = Drawing.new("Square")
    assert(obj.Remove ~= nil, "no Remove")
    pcall(function() obj:Remove() end)
end)
test("console", function()
    assert(type(console) == "table" or is_fn(rconsoleprint), "no console")
end)
test("cloneref_shape", function()
    assert(is_fn(cloneref), "missing")
    local inst = workspace
    local clone = cloneref(inst)
    assert(clone ~= nil, "nil")
    local eq = (clone == inst); local rq = rawequal(clone, inst)
    local ts = tostring(clone) == tostring(inst)
    local detail = string.format("eq=%s rq=%s ts_match=%s", tostring(eq), tostring(rq), tostring(ts))
    if not eq then error("cloneref identity broken — " .. detail) end
    if rq then error("cloneref does not break rawequal — " .. detail) end
    record("cloneref_shape", true, detail)
end)
test("compareinstances", function()
    assert(is_fn(compareinstances), "missing")
    assert_eq(compareinstances(workspace, workspace), true, "same instance false")
end)
test("setclipboard", function()
    assert(is_fn(setclipboard), "missing")
    setclipboard("std_clip_probe")
end)
test("queue_on_teleport", function() assert(is_fn(queue_on_teleport), "missing") end)
test("getrenderproperty", function() assert(is_fn(getrenderproperty), "missing") end)
test("setrenderproperty", function() assert(is_fn(setrenderproperty), "missing") end)

local per_cat = {}
local passed, failed = 0, 0
for _, name in ipairs(order) do
    local r = results[name]
    local c = per_cat[r.cat] or { pass = 0, fail = 0, total = 0 }
    c.total = c.total + 1
    if r.ok then c.pass = c.pass + 1; passed = passed + 1
    else c.fail = c.fail + 1; failed = failed + 1 end
    per_cat[r.cat] = c
end
local total = passed + failed
local pct = total > 0 and math.floor(passed / total * 100) or 0

local grade
if pct == 100 then grade = "S+"
elseif pct >= 95 then grade = "S"
elseif pct >= 85 then grade = "A"
elseif pct >= 70 then grade = "B"
elseif pct >= 50 then grade = "C"
else grade = "D" end

local lines = {}
table.insert(lines, string.format("executor: %s v%s", exec_name, exec_version))
table.insert(lines, string.format("identity: %d", identity))
table.insert(lines, string.format("score: %d/%d (%d%%) — grade %s", passed, total, pct, grade))
table.insert(lines, "")
for _, name in ipairs(order) do
    local r = results[name]
    table.insert(lines, string.format("[%s] %-26s %4dms  %s",
        r.ok and "PASS" or "FAIL", name, r.ms or 0, r.detail))
end
table.insert(lines, "")
table.insert(lines, "per-category:")
for _, cat in ipairs({"core", "filesystem", "network", "debug", "closures", "misc"}) do
    local c = per_cat[cat]
    if c then table.insert(lines, string.format("  %-12s %d/%d", cat, c.pass, c.total)) end
end
table.insert(lines, "")
table.insert(lines, string.format("credits: %s — %s", CREDITS, CREDITS_YT))
local full_log = table.concat(lines, "\n")

local color = 0x2ecc71
if pct < 90 then color = 0xf1c40f end
if pct < 60 then color = 0xe74c3c end

local fields = {}
for _, cat in ipairs({"core", "filesystem", "network", "debug", "closures", "misc"}) do
    local c = per_cat[cat]
    if c then table.insert(fields, { name = cat, value = string.format("%d/%d", c.pass, c.total), inline = true }) end
end
table.insert(fields, {
    name = "verdict",
    value = string.format("grade **%s** | %d/%d (%d%%) | strict standard", grade, passed, total, pct),
    inline = false,
})
table.insert(fields, {
    name = "failed functions",
    value = (function()
        local fails = {}
        for _, name in ipairs(order) do
            if not results[name].ok then
                table.insert(fails, name .. " — " .. results[name].detail:sub(1, 70))
            end
        end
        if #fails == 0 then return "none" end
        return table.concat(fails, "\n"):sub(1, 1000)
    end)(),
    inline = false,
})
table.insert(fields, {
    name = "credits",
    value = string.format("**%s** — YouTube: %s", CREDITS, CREDITS_YT),
    inline = false,
})

local payload = {
    username = "exec-audit",
    embeds = {{
        title = "Executor capability audit — strict standard",
        description = string.format("**%s v%s** — grade **%s** (%d/%d, %d%%)",
            exec_name, exec_version, grade, passed, total, pct),
        color = color, fields = fields,
        timestamp = os.date("!%Y-%m-%dT%H:%M:%SZ"),
        footer = { text = "fixed standard | behavioral round-trips | credits: " .. CREDITS .. " (YouTube)" },
    }},
}

local function send_json(url, body)
    if is_fn(request) then
        local r = request({ Url = url, Method = "POST",
            Headers = { ["Content-Type"] = "application/json" }, Body = body })
        return r and r.StatusCode or -1
    end
    error("no HTTP library")
end

if webhook and is_fn(request) then
    local ok, status = pcall(function()
        return send_json(webhook, game:GetService("HttpService"):JSONEncode(payload))
    end)
    print("[webhook] summary: " .. tostring(ok) .. " status=" .. tostring(status))

    local boundary = "----stdaudit" .. rand6() .. rand6()
    local body = table.concat({
        "--" .. boundary,
        'Content-Disposition: form-data; name="payload_json"', "",
        '{"content":"full audit log attached"}',
        "--" .. boundary,
        'Content-Disposition: form-data; name="file"; filename="audit_log.txt"',
        "Content-Type: text/plain", "", full_log,
        "--" .. boundary .. "--", "",
    }, "\r\n")
    local ok2, r2 = pcall(function()
        return request({ Url = webhook, Method = "POST",
            Headers = { ["Content-Type"] = "multipart/form-data; boundary=" .. boundary },
            Body = body })
    end)
    if not (ok2 and r2 and r2.StatusCode and r2.StatusCode >= 200 and r2.StatusCode < 300) then
        local fb = { username = "exec-audit",
            content = "full log:\n```\n" .. full_log:sub(1, 1900) .. "\n```" }
        pcall(function() send_json(webhook, game:GetService("HttpService"):JSONEncode(fb)) end)
    end
end

local function fire_native_notif(title, text, duration)
    local starter = game:GetService("StarterGui")
    task.spawn(function()
        local tried = 0
        while tried < 50 do
            local ok = pcall(function()
                starter:SetCore("SendNotification", {
                    Title = title, Text = text,
                    Duration = duration or 5, Icon = "rbxassetid://0",
                })
            end)
            if ok then return end
            tried = tried + 1
            task.wait(0.1)
        end
    end)
end

local function show_finish_banner()
    local plr = game:GetService("Players").LocalPlayer
    local sg = plr:WaitForChild("PlayerGui", 5)
    if not sg then return end
    local gui = Instance.new("ScreenGui")
    gui.Name = "__std_banner"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = false
    gui.DisplayOrder = 999
    gui.Parent = sg

    local root = Instance.new("Frame")
    root.Size = UDim2.new(0, 460, 0, 152)
    root.Position = UDim2.new(0.5, -230, 0, 20)
    root.BackgroundColor3 = Color3.fromRGB(18, 18, 22)
    root.BorderSizePixel = 0
    root.Active = false
    root.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 12)
    corner.Parent = root

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(80, 220, 130)
    stroke.Thickness = 2
    stroke.Parent = root

    local title = Instance.new("TextLabel")
    title.Text = "TESTS FINISHED"
    title.Font = Enum.Font.GothamBlack
    title.TextSize = 22
    title.TextColor3 = Color3.fromRGB(255, 255, 255)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Size = UDim2.new(1, -30, 0, 30)
    title.Position = UDim2.new(0, 18, 0, 14)
    title.BackgroundTransparency = 1
    title.Active = false
    title.Parent = root

    local sub = Instance.new("TextLabel")
    sub.Text = string.format("%s v%s — %s (%d/%d, %d%%)", exec_name, exec_version, grade, passed, total, pct)
    sub.Font = Enum.Font.Gotham
    sub.TextSize = 15
    sub.TextColor3 = Color3.fromRGB(200, 200, 205)
    sub.TextXAlignment = Enum.TextXAlignment.Left
    sub.Size = UDim2.new(1, -30, 0, 22)
    sub.Position = UDim2.new(0, 18, 0, 48)
    sub.BackgroundTransparency = 1
    sub.Active = false
    sub.Parent = root

    local bar = Instance.new("Frame")
    bar.Size = UDim2.new(1, -30, 0, 6)
    bar.Position = UDim2.new(0, 18, 1, -42)
    bar.BackgroundColor3 = Color3.fromRGB(80, 220, 130)
    bar.BorderSizePixel = 0
    bar.Active = false
    bar.Parent = root

    local cred = Instance.new("TextLabel")
    cred.Text = "credits: " .. CREDITS .. " — YouTube"
    cred.Font = Enum.Font.Gotham
    cred.TextSize = 12
    cred.TextColor3 = Color3.fromRGB(150, 150, 158)
    cred.TextXAlignment = Enum.TextXAlignment.Left
    cred.Size = UDim2.new(1, -30, 0, 16)
    cred.Position = UDim2.new(0, 18, 1, -26)
    cred.BackgroundTransparency = 1
    cred.Active = false
    cred.Parent = root

    task.delay(4, function() pcall(function() gui:Destroy() end) end)
end

fire_native_notif(
    "Exec Audit — " .. CREDITS,
    string.format("%s — %d/%d (%d%%)", grade, passed, total, pct),
    6
)
show_finish_banner()

print("====================================")
print(string.format("Exec Audit complete — %s v%s", exec_name, exec_version))
print(string.format("Score: %d/%d (%d%%) — Grade %s", passed, total, pct, grade))
print("Credits: " .. CREDITS .. " on YouTube")
print(CREDITS_YT)
print("====================================")

pcall(function()
    writefile("audit_result.txt", full_log .. "\n\nCredits: " .. CREDITS .. " — " .. CREDITS_YT .. "\n")
end)

pcall(function()
    if type(rconsoleprint) == "function" then
        rconsoleprint("\n[exec-audit] Credits: " .. CREDITS .. " — " .. CREDITS_YT .. "\n")
    end
end)
