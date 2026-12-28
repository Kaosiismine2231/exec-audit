-- language: Luau, file: loader.lua
local URL = "https://raw.githubusercontent.com/Kaosiismine2231/exec-audit/main/audit.lua"
local src = game:HttpGet(URL)
local fn, err = loadstring(src, "audit.lua")
if not fn then fn, err = load(src, "audit.lua") end
if not fn then
    warn("Failed to load audit.lua: " .. tostring(err))
    return
end
pcall(fn)
