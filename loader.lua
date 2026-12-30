-- language: Luau, file: loader.lua
-- Executor Audit loader — integrity-checked, error-surfaced.
-- Credits: TJ_Techs (YouTube)

local URL = "https://raw.githubusercontent.com/Kaosiismine2231/exec-audit/main/audit.lua"

-- Pin this to the SHA-256 of the audit.lua you intend to run.
-- Update it whenever audit.lua changes. Leave nil to skip verification
-- (NOT recommended for a security tool — see note below).
local EXPECTED_SHA256 = nil

local function log(msg) warn("[exec-audit/loader] " .. tostring(msg)) end

-- 0. Identify the executor so failures are attributable.
do
    local ok, n, v = pcall(identifyexecutor)
    if ok then print(string.format("[exec-audit/loader] executor=%s v%s", tostring(n), tostring(v))) end
end

-- 1. Fetch with error handling.
local ok_fetch, src = pcall(function() return game:HttpGet(URL, true) end)
if not ok_fetch then
    log("fetch failed: " .. tostring(src))
    return
end
if type(src) ~= "string" or #src == 0 then
    log("fetch returned empty body (404? network?): " .. tostring(#src))
    return
end

-- 2. Integrity check (skipped if EXPECTED_SHA256 is nil).
if EXPECTED_SHA256 then
    local ok_hash, got = pcall(function()
        return crypt.hash(src, "sha256")
    end)
    if not ok_hash then
        log("crypt.hash unavailable — cannot verify integrity; refusing to run")
        return
    end
    if tostring(got):lower() ~= tostring(EXPECTED_SHA256):lower() then
        log(string.format("integrity mismatch!\n  expected: %s\n  got:      %s\n  refusing to run.", EXPECTED_SHA256, got))
        return
    end
end

-- 3. Compile with a chunk name so stack traces are readable.
local fn, err = loadstring(src, "@exec-audit/audit.lua")
if not fn then
    local fn2, err2 = load(src, "@exec-audit/audit.lua")
    if fn2 then
        log("loadstring failed (" .. tostring(err) .. "); fell back to load() — unusual executor")
        fn = fn2
    else
        log("compile failed: " .. tostring(err) .. " | load() also failed: " .. tostring(err2))
        return
    end
end

-- 4. Run and surface runtime errors instead of swallowing them.
local ok_run, run_err = pcall(fn)
if not ok_run then
    log("audit.lua runtime error: " .. tostring(run_err))
    return
end
