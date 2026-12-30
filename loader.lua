-- language: Luau, file: loader.lua
-- Executor Audit Loader
-- Fetches and runs audit.lua from GitHub

local URL = "https://raw.githubusercontent.com/Kaosiismine2231/exec-audit/main/audit.lua"

local function show_error(msg)
    local plr = game:GetService("Players").LocalPlayer
    local sg = plr and plr:WaitForChild("PlayerGui", 5)
    if not sg then return end

    local old = sg:FindFirstChild("__exec_audit_err")
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "__exec_audit_err"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 2147483647
    gui.Parent = sg

    local f = Instance.new("Frame")
    f.Size = UDim2.new(0, 560, 0, 140)
    f.Position = UDim2.new(0.5, -280, 0.5, -70)
    f.BackgroundColor3 = Color3.fromRGB(30, 16, 16)
    f.BorderSizePixel = 0
    f.Parent = gui

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 10)
    c.Parent = f

    local l = Instance.new("TextLabel")
    l.Text = "Executor Audit Loader Error\n" .. tostring(msg)
    l.Font = Enum.Font.Gotham
    l.TextSize = 13
    l.TextColor3 = Color3.fromRGB(255, 200, 200)
    l.TextWrapped = true
    l.Size = UDim2.new(1, -24, 1, -24)
    l.Position = UDim2.new(0, 12, 0, 12)
    l.BackgroundTransparency = 1
    l.Parent = f
end

local ok_fetch, src = pcall(function()
    return game:HttpGet(URL)
end)

if not ok_fetch or type(src) ~= "string" or #src < 50 then
    show_error("Failed to fetch audit.lua from GitHub.\nCheck that audit.lua exists on the main branch.")
    return
end

if src:find("404: Not Found", 1, true) or src:find("<!DOCTYPE", 1, true) then
    show_error("GitHub returned an error page instead of audit.lua.")
    return
end

local fn, compile_err = loadstring(src, "audit.lua")
if not fn then
    fn, compile_err = load(src, "audit.lua")
end

if not fn then
    show_error("Compile failed: " .. tostring(compile_err))
    return
end

local ok_run, run_err = pcall(fn)
if not ok_run then
    show_error("Runtime error: " .. tostring(run_err))
end
