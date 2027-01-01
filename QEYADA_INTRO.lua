--[[ QEYADA INTRO - instant cached loader
     Every Execute downloads only this tiny loader (2 KB).
     The big intro payload is cached on the device after the first run,
     so later runs start from local storage with no download at all.
     Within the same session the compiled payload is reused instantly.
     v18: no black screen, no cover, no punch-in - the game stays
     normal until the video's first frame appears naturally, with the
     FRANK Hub name already on it. Nothing gets hidden anywhere. ]]

local VER = "v18"
local PAYLOAD_URL = "https://raw.githubusercontent.com/Alaqrabaty-Soveti/improved-fortnight/main/QEYADA_PAYLOAD.lua"
local CACHE = "qeyada_intro_payload.lua"
local VERF = "qeyada_intro_ver.txt"

local function run(src)
        _G.QEYADA_INTRO_SRC = src
        _G.QEYADA_INTRO_VER = VER
        local f, err = loadstring(src)
        if not f then
                print("[QEYADA] compile error: " .. tostring(err))
                return
        end
        _G.QEYADA_INTRO_FN = f
        f()
end

local ok, err = pcall(function()
        -- same session AND same version and already compiled: start
        -- instantly. A payload of an OLDER version still in memory from
        -- a previous Execute must never run again.
        if type(_G.QEYADA_INTRO_FN) == "function" and _G.QEYADA_INTRO_VER == VER then
                _G.QEYADA_INTRO_FN()
                return
        end
        if _G.QEYADA_INTRO_VER == VER and type(_G.QEYADA_INTRO_SRC) == "string" and #_G.QEYADA_INTRO_SRC > 100000 then
                run(_G.QEYADA_INTRO_SRC)
                return
        end
        -- cached on disk from a previous session? Only trusted when the
        -- version matches AND the payload really contains this build's
        -- marker, so a stale cached file can never survive an update
        local cached = false
        if typeof(isfile) == "function" and isfile(CACHE) and isfile(VERF) then
                local okv, v = pcall(readfile, VERF)
                if okv and tostring(v):gsub("%s+", "") == VER then
                        local oks, s = pcall(readfile, CACHE)
                        if oks and type(s) == "string" and #s > 100000
                                and string.find(s, "QEYADA-PAYLOAD-BUILD-" .. VER, 1, true) then
                                run(s)
                                cached = true
                        end
                end
        end
        if cached then
                return
        end
        -- first run after an update: download once, cache forever
        local src = game:HttpGet(PAYLOAD_URL .. "?cb=" .. VER)
        if type(src) ~= "string" or #src < 100000 then
                error("payload download failed")
        end
        if typeof(writefile) == "function" then
                pcall(function()
                        writefile(CACHE, src)
                        writefile(VERF, VER)
                end)
        end
        run(src)
end)

if not ok then
        print("[QEYADA INTRO] loader error: " .. tostring(err))
end
