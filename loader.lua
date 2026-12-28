-- language: Luau, file: loader.lua
-- Executor Audit Loader — in-game GUI (sUNC / UNC / Safety tabs)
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
