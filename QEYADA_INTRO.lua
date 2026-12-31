--[[ QEYADA INTRO - instant cached loader
     Every Execute downloads only this tiny loader (2 KB).
     The big intro payload is cached on the device after the first run,
     so later runs start from local storage with no download at all.
     Within the same session the compiled payload is reused instantly.
     v16: even the download wait shows the FRANK Hub name (boot name).
     Nothing gets hidden anywhere. ]]

local VER = "v16"
local PAYLOAD_URL = "https://raw.githubusercontent.com/Alaqrabaty-Soveti/improved-fortnight/main/QEYADA_PAYLOAD.lua"
local CACHE = "qeyada_intro_payload.lua"
local VERF = "qeyada_intro_ver.txt"

------------------------------------------------------------------
-- v16 BOOT NAME: while the payload is being prepared (first run
-- after an update: download + decode), the FRANK Hub name is ALREADY
-- on screen in its final top-left slot - the executor never sits on
-- a bare screen. It is destroyed the moment the payload's own intro
-- (same name, same slot) is up. Fully optional: if any of this fails
-- the intro itself is unaffected.
pcall(function()
        if typeof(_G.QEYADA_BOOT_GUI) == "Instance" then
                pcall(function() _G.QEYADA_BOOT_GUI:Destroy() end)
        end
        _G.QEYADA_BOOT_GUI = nil
        local boot = Instance.new("ScreenGui")
        boot.Name = "QEYADA_BOOT_NAME"
        boot.IgnoreGuiInset = true
        boot.ResetOnSpawn = false
        boot.DisplayOrder = 2147483646 -- just under the payload's own max
        boot.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        local lbl = Instance.new("TextLabel")
        lbl.Name = "FRANKHubBoot"
        lbl.BackgroundTransparency = 1
        lbl.AnchorPoint = Vector2.new(0, 0)
        lbl.Position = UDim2.fromOffset(16, 12)
        lbl.Size = UDim2.new(0.30, 0, 0, 60)
        lbl.TextXAlignment = Enum.TextXAlignment.Left
        lbl.TextYAlignment = Enum.TextYAlignment.Center
        lbl.Text = "FRANK Hub"
        lbl.TextColor3 = Color3.fromRGB(224, 24, 36)
        lbl.TextStrokeColor3 = Color3.fromRGB(232, 178, 58)
        lbl.TextStrokeTransparency = 0.12
        lbl.TextScaled = true
        lbl.Font = Enum.Font.GothamBlack
        lbl.ZIndex = 1
        lbl.Parent = boot
        local parented = false
        pcall(function()
                boot.Parent = game:GetService("CoreGui")
                parented = true
        end)
        if not parented then
                pcall(function()
                        boot.Parent = game:GetService("Players").LocalPlayer.PlayerGui
                        parented = true
                end)
        end
        if parented then
                _G.QEYADA_BOOT_GUI = boot
        else
                pcall(function() boot:Destroy() end)
        end
end)

local function closeBoot()
        pcall(function()
                if typeof(_G.QEYADA_BOOT_GUI) == "Instance" then
                        _G.QEYADA_BOOT_GUI:Destroy()
                end
        end)
        _G.QEYADA_BOOT_GUI = nil
end

local function run(src)
        _G.QEYADA_INTRO_SRC = src
        _G.QEYADA_INTRO_VER = VER
        local f, err = loadstring(src)
        if not f then
                print("[QEYADA] compile error: " .. tostring(err))
                closeBoot()
                return
        end
        _G.QEYADA_INTRO_FN = f
        f()
        -- the payload's own intro (instant name, gleam) is up now
        closeBoot()
end

local ok, err = pcall(function()
        -- same session AND same version and already compiled: start
        -- instantly. A payload of an OLDER version still in memory from
        -- a previous Execute must never run again.
        if type(_G.QEYADA_INTRO_FN) == "function" and _G.QEYADA_INTRO_VER == VER then
                _G.QEYADA_INTRO_FN()
                closeBoot()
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
        closeBoot()
        print("[QEYADA INTRO] loader error: " .. tostring(err))
end
