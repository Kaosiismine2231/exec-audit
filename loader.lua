-- language: Luau, file: loader.lua
-- Executor Audit Loader — in-game GUI only, zero external console output
-- Credits: TJ_Techs (YouTube)

getgenv().__exec_audit_credits = {
    CREDITS = "TJ_Techs",
    CREDITS_YT = "https://www.youtube.com/@TJ_Techs",
}

local URL = "https://raw.githubusercontent.com/Kaosiismine2231/exec-audit/main/audit.lua"
local src, fetch_err = game:HttpGet(URL), nil

if type(src) ~= "string" or #src < 20 or src:find("404: Not Found", 1, true) then
    getgenv().__exec_audit_show_error(
        "Could not fetch audit.lua from GitHub.\nMake sure audit.lua is uploaded to the main branch.\nResponse: "
        .. tostring(src):sub(1, 120)
    )
    return
end

local fn, compile_err = loadstring(src, "audit.lua")
if not fn then
    fn, compile_err = load(src, "audit.lua")
end

if not fn then
    getgenv().__exec_audit_show_error(
        "loadstring failed on audit.lua: " .. tostring(compile_err)
    )
    return
end

local ok, run_err = pcall(fn)
if not ok then
    getgenv().__exec_audit_show_error(
        "Runtime error in audit.lua: " .. tostring(run_err)
    )
end
