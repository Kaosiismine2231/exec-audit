-- language: Luau, file: loader.lua
-- Usage: paste your Discord webhook URL between the quotes on line 5, execute.
-- Never commit a real webhook into this public file.

local WEBHOOK = "" -- <-- PASTE YOUR DISCORD WEBHOOK URL HERE

if WEBHOOK ~= "" then
    getgenv().__exec_audit_webhook = WEBHOOK
end

local SOURCE_URL = "https://raw.githubusercontent.com/Kaosiismine2231/exec-audit/main/audit.lua"

local ok, src = pcall(function()
    return game:HttpGet(SOURCE_URL, true)
end)

if not ok or type(src) ~= "string" or #src < 100 then
    warn("[exec-audit] failed to fetch audit.lua: " .. tostring(src))
    return
end

local chunk, err = loadstring(src, "=exec_audit")
if not chunk then
    warn("[exec-audit] compile error: " .. tostring(err))
    return
end

local run_ok, run_err = pcall(chunk)
if not run_ok then
    warn("[exec-audit] runtime error: " .. tostring(run_err))
end
