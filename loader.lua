-- language: Luau, file: loader.lua
-- Executor Capability + Safety Audit Loader
-- Reads global `webhookurl` set above the loadstring.
-- Fallback: exec_audit_webhook.txt -> one-time input prompt.
-- Credits: TJ_Techs (YouTube)

local WEBHOOK_FILE = "exec_audit_webhook.txt"
local CREDITS = "TJ_Techs"
local CREDITS_YT = "https://www.youtube.com/@TJ_Techs"

local function is_valid_webhook(url)
    return type(url) == "string"
        and url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
end

local webhook = nil
do
    local g = getgenv()
    if g and is_valid_webhook(g.webhookurl) then
        webhook = g.webhookurl
    elseif type(webhookurl) == "string" and is_valid_webhook(webhookurl) then
        webhook = webhookurl
    end
end

if not webhook and isfile and isfile(WEBHOOK_FILE) then
    local ok, saved = pcall(readfile, WEBHOOK_FILE)
    if ok and is_valid_webhook(saved and saved:gsub("%s+", "")) then
        webhook = saved:gsub("%s+", "")
    end
end

if not webhook and type(input) == "function" then
    local ok, res = pcall(input, "Discord webhook URL (one-time setup):", "https://discord.com/api/webhooks/...")
    if ok and is_valid_webhook(res and res:gsub("%s+", "")) then
        webhook = res:gsub("%s+", "")
        pcall(writefile, WEBHOOK_FILE, webhook)
    end
end

-- Inject webhook into shared env so audit.lua can read it
getgenv().__exec_audit_webhook = webhook

-- Pull and run the full audit engine
local ok, err = pcall(function()
    local src = game:HttpGet("https://raw.githubusercontent.com/Kaosiismine2231/exec-audit/main/audit.lua")
    local fn = loadstring(src)
    if not fn then error("loadstring failed on audit.lua") end
    fn()
end)

if not ok then
    warn("[exec-audit] loader error: " .. tostring(err))
end
