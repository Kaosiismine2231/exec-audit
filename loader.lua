-- language: Luau, file: loader.lua
-- Executor Audit Loader — in-game GUI only (no external console)
-- Credits: TJ_Techs (YouTube)

getgenv().__exec_audit_credits = {
    CREDITS = "TJ_Techs",
    CREDITS_YT = "https://www.youtube.com/@TJ_Techs",
}

local ok, err = pcall(function()
    local src = game:HttpGet("https://raw.githubusercontent.com/Kaosiismine2231/exec-audit/main/audit.lua")
    local fn = loadstring(src)
    if not fn then error("loadstring failed on audit.lua") end
    fn()
end)

if not ok then
    warn("[exec-audit] loader error: " .. tostring(err))
end
