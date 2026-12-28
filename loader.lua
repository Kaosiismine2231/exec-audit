-- language: Luau, file: loader.lua
-- Executor Audit Loader — UI, sUNC bank, UNC bank, Safety verdict
-- No webhook. Reports via UI, Roblox console, and audit_result.txt.
-- Credits: TJ_Techs (YouTube)

local CREDITS = "TJ_Techs"
local CREDITS_YT = "https://www.youtube.com/@TJ_Techs"

getgenv().__exec_audit_credits = { CREDITS = CREDITS, CREDITS_YT = CREDITS_YT }

local ok, err = pcall(function()
    local src = game:HttpGet("https://raw.githubusercontent.com/Kaosiismine2231/exec-audit/main/audit.lua")
    local fn = loadstring(src)
    if not fn then error("loadstring failed on audit.lua") end
    fn()
end)

if not ok then
    warn("[exec-audit] loader error: " .. tostring(err))
end
