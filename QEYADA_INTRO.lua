--[[ QEYADA INTRO - instant cached loader
     Every Execute downloads only this tiny loader (2 KB).
     The big intro payload is cached on the device after the first run,
     so later runs start from local storage with no download at all.
     Within the same session the compiled payload is reused instantly.
     v18: no black screen, no cover, no punch-in - the game stays
     normal until the video's first frame appears naturally, with the
     FRANK Hub name already on it. Nothing gets hidden anywhere.
     v19 SOUND ISOLATOR: the instant the intro runs, NOTHING in the
     game makes a sound except the intro itself. Every Sound in the
     game is muted (its original volume is saved first), any Sound
     added during the intro is muted too, a small watchdog keeps
     everything silent while the intro plays, and the moment the intro
     ends the game gets its sound back exactly as it was.
     v20 FAST START: the reveal only ever waits on the first frame's
     own sheet + the FRANK Hub name - every other sheet is decoded in
     the background right after the reveal, so the intro appears
     noticeably faster on any device. ]]

local VER = "v20"
local PAYLOAD_URL = "https://raw.githubusercontent.com/Alaqrabaty-Soveti/improved-fortnight/main/QEYADA_PAYLOAD.lua"
local CACHE = "qeyada_intro_payload.lua"
local VERF = "qeyada_intro_ver.txt"

------------------------------------------------------------------
-- v19 SOUND ISOLATOR: only the intro makes sound
------------------------------------------------------------------
local SOUND_SAVE = {} -- [Sound] = its original volume
local SOUND_CONN = nil
local SOUND_ACTIVE = false

local function soundOwnedByIntro(s)
        local p = s
        while typeof(p) == "Instance" do
                if p.Name == "QEYADA_INTRO_GUI" then
                        return true -- never touch the intro's own audio
                end
                p = p.Parent
        end
        return false
end

local function muteOne(s)
        if typeof(s) ~= "Instance" or not s:IsA("Sound") then
                return
        end
        if soundOwnedByIntro(s) then
                return
        end
        if SOUND_SAVE[s] == nil then
                SOUND_SAVE[s] = s.Volume -- remember the real value ONCE
        end
        s.Volume = 0
end

local function muteAllGame()
        -- a previous run's isolator (if any) is cleaned up first so two
        -- runs can never fight over the volumes
        pcall(function()
                if typeof(_G.QEYADA_UNMUTE_GAME) == "function" then
                        _G.QEYADA_UNMUTE_GAME()
                end
        end)
        SOUND_ACTIVE = true
        pcall(function()
                local all = game:GetDescendants()
                for i = 1, #all do
                        muteOne(all[i])
                end
        end)
        pcall(function()
                SOUND_CONN = game.DescendantAdded:Connect(function(s)
                        if SOUND_ACTIVE then
                                pcall(muteOne, s)
                        end
                end)
        end)
        -- some games force their music volume back up: keep it silenced
        task.spawn(function()
                while SOUND_ACTIVE do
                        task.wait(0.5)
                        if not SOUND_ACTIVE then
                                break
                        end
                        for s in pairs(SOUND_SAVE) do
                                pcall(function()
                                        if s.Parent and s.Volume ~= 0 then
                                                s.Volume = 0
                                        end
                                end)
                        end
                end
        end)
end

local function unmuteAllGame()
        SOUND_ACTIVE = false -- also stops the watchdog loop
        pcall(function()
                if SOUND_CONN then
                        SOUND_CONN:Disconnect()
                end
        end)
        SOUND_CONN = nil
        for s, v in pairs(SOUND_SAVE) do
                pcall(function()
                        if typeof(s) == "Instance" and s.Parent then
                                s.Volume = v
                        end
                end)
        end
        for s in pairs(SOUND_SAVE) do
                SOUND_SAVE[s] = nil
        end
end

_G.QEYADA_MUTE_GAME = muteAllGame
_G.QEYADA_UNMUTE_GAME = unmuteAllGame
pcall(function()
        if typeof(getgenv) == "function" then
                local gv = getgenv()
                if typeof(gv) == "table" then
                        gv.QEYADA_MUTE_GAME = muteAllGame
                        gv.QEYADA_UNMUTE_GAME = unmuteAllGame
                end
        end
end)

-- THE MOMENT: execute = the whole game goes silent, only the intro
-- will make sound from now on
muteAllGame()

local function restoreGameSound()
        pcall(unmuteAllGame)
end

local function run(src)
        _G.QEYADA_INTRO_SRC = src
        _G.QEYADA_INTRO_VER = VER
        local f, err = loadstring(src)
        if not f then
                print("[QEYADA] compile error: " .. tostring(err))
                restoreGameSound()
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
        restoreGameSound()
end
