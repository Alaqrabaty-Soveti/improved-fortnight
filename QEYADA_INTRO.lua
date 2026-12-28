--[[ QEYADA INTRO PLAYER v1
        Plays the intro video + synced audio, fully free hosting (GitHub raw).
        Requires executor functions: game:HttpGet, writefile, getcustomasset.
        Deliverable loader:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/Alaqrabaty-Soveti/improved-fortnight/main/QEYADA_INTRO.lua"))()
]]

local CONFIG = {
        BASE         = "https://raw.githubusercontent.com/Alaqrabaty-Soveti/improved-fortnight/main/data/",
        VIDEO_PREFIX = "vid_",
        AUDIO_PREFIX = "aud_",
        VIDEO_CHUNKS = 10,
        AUDIO_CHUNKS = 1,
        VIDEO_FILE   = "qeyada_intro_video.mp4",
        AUDIO_FILE   = "qeyada_intro_audio.mp3",
        VIDEO_W      = 1280,
        VIDEO_H      = 720,
        FADE_OUT     = 0.9,
}

local Players   = game:GetService("Players")
local TweenSvc  = game:GetService("TweenService")
local localPlayer = Players.LocalPlayer
local playerGui = localPlayer and localPlayer:WaitForChild("PlayerGui")

local genv = (typeof(getgenv) == "function" and getgenv()) or _G

-- stop a previous run if it is still alive
if typeof(genv.QEYADA_INTRO_STOP) == "function" then
        pcall(genv.QEYADA_INTRO_STOP)
end

local function makeErrorGui(msg)
        local g = Instance.new("ScreenGui")
        g.Name = "QEYADA_INTRO_GUI"
        g.IgnoreGuiInset = true
        g.DisplayOrder = 999999
        g.ResetOnSpawn = false
        local bg = Instance.new("Frame")
        bg.Size = UDim2.fromScale(1, 1)
        bg.BackgroundColor3 = Color3.new(0, 0, 0)
        bg.BorderSizePixel = 0
        bg.Parent = g
        local txt = Instance.new("TextLabel")
        txt.Size = UDim2.fromScale(0.9, 0.4)
        txt.Position = UDim2.fromScale(0.05, 0.3)
        txt.BackgroundTransparency = 1
        txt.Font = Enum.Font.GothamBold
        txt.TextSize = 18
        txt.TextColor3 = Color3.fromRGB(255, 80, 80)
        txt.TextWrapped = true
        txt.Text = "QEYADA INTRO ERROR: " .. tostring(msg)
        txt.Parent = bg
        if playerGui then g.Parent = playerGui end
        task.delay(5, function() pcall(function() g:Destroy() end) end)
        return g
end

if not playerGui then
        warn("[QEYADA INTRO] no LocalPlayer / PlayerGui (Studio edit mode?)")
        return
end

if typeof(writefile) ~= "function" or typeof(getcustomasset) ~= "function" then
        warn("[QEYADA INTRO] executor missing writefile/getcustomasset")
        makeErrorGui("executor missing writefile/getcustomasset")
        return
end

-- fresh gui
local old = playerGui:FindFirstChild("QEYADA_INTRO_GUI")
if old then old:Destroy() end

local gui = Instance.new("ScreenGui")
gui.Name = "QEYADA_INTRO_GUI"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 999999
gui.ResetOnSpawn = false
gui.Parent = playerGui

local black = Instance.new("Frame")
black.Name = "BlackBase"
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BorderSizePixel = 0
black.ZIndex = 1
black.Parent = gui

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(0.5, 0.5)
status.Position = UDim2.fromScale(0.5, 0.5)
status.Size = UDim2.fromScale(0.6, 0.1)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 16
status.TextColor3 = Color3.fromRGB(160, 160, 160)
status.Text = "QEYADA :: loading intro"
status.ZIndex = 2
status.Parent = black

local video = Instance.new("VideoFrame")
video.Name = "IntroVideo"
video.BackgroundTransparency = 1
video.AnchorPoint = Vector2.new(0.5, 0.5)
video.Position = UDim2.fromScale(0.5, 0.5)
video.Size = UDim2.fromScale(1, 1)
video.Looped = false
video.ZIndex = 3
video.Visible = false
video.Parent = gui

local overlay = Instance.new("Frame")
overlay.Name = "FadeOverlay"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundColor3 = Color3.new(0, 0, 0)
overlay.BackgroundTransparency = 1
overlay.BorderSizePixel = 0
overlay.ZIndex = 10
overlay.Parent = gui

-- cover-fit the 16:9 video over the screen (crops edges like ScaleType Crop)
local function fitVideo()
        local vp = gui.AbsoluteSize
        if vp.X <= 1 or vp.Y <= 1 then
                local cam = workspace.CurrentCamera
                if cam then vp = cam.ViewportSize end
        end
        local scale = math.max(vp.X / CONFIG.VIDEO_W, vp.Y / CONFIG.VIDEO_H)
        video.Size = UDim2.fromOffset(CONFIG.VIDEO_W * scale, CONFIG.VIDEO_H * scale)
end
fitVideo()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitVideo)

-- stop hook
genv.QEYADA_INTRO_STOP = function()
        pcall(function() gui:Destroy() end)
end

-- base64 decoder (pure Luau, table-based)
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local LUT = table.create(256)
for i = 1, #B64 do
        LUT[B64:byte(i)] = i - 1
end

local function b64decode(s)
        s = s:gsub("%s+", "")
        local len = #s
        while len > 0 and s:sub(len, len) == "=" do
                len -= 1
        end
        local out = table.create(len)
        local oi = 0
        local i = 1
        local char = string.char
        while i + 3 <= len do
                local a = LUT[s:byte(i)] or 0
                local b = LUT[s:byte(i + 1)] or 0
                local c = LUT[s:byte(i + 2)] or 0
                local d = LUT[s:byte(i + 3)] or 0
                local n = a * 262144 + b * 4096 + c * 64 + d
                oi += 1
                out[oi] = char(n // 65536 % 256)
                oi += 1
                out[oi] = char(n // 256 % 256)
                oi += 1
                out[oi] = char(n % 256)
                i += 4
        end
        local rem = len - i + 1
        if rem == 3 then
                local a = LUT[s:byte(i)] or 0
                local b = LUT[s:byte(i + 1)] or 0
                local c = LUT[s:byte(i + 2)] or 0
                local n = a * 4096 + b * 64 + c
                oi += 1
                out[oi] = char(n // 1024 % 256)
                oi += 1
                out[oi] = char(n % 256)
        elseif rem == 2 then
                local a = LUT[s:byte(i)] or 0
                local b = LUT[s:byte(i + 1)] or 0
                local n = a * 64 + b
                oi += 1
                out[oi] = char(n // 16 % 256)
        end
        return table.concat(out, "", 1, oi)
end

local function fetchChunks(prefix, count)
        local parts = table.create(count)
        for i = 1, count do
                local url = CONFIG.BASE .. prefix .. string.format("%02d", i) .. ".txt"
                local ok, data = pcall(function()
                        return game:HttpGet(url)
                end)
                if not ok or typeof(data) ~= "string" or #data < 16 then
                        error("download failed: " .. url)
                end
                parts[i] = data
                status.Text = "QEYADA :: loading " .. prefix .. i .. "/" .. count
        end
        return table.concat(parts)
end

local finished = false
local function finish()
        if finished then
                return
        end
        finished = true
        pcall(function()
                TweenSvc:Create(overlay, TweenInfo.new(CONFIG.FADE_OUT), { BackgroundTransparency = 0 }):Play()
        end)
        task.wait(CONFIG.FADE_OUT)
        pcall(function() gui:Destroy() end)
        pcall(function() if typeof(delfile) == "function" then delfile(CONFIG.VIDEO_FILE) delfile(CONFIG.AUDIO_FILE) end end)
        print("[QEYADA INTRO] finished")
        if typeof(genv.QEYADA_INTRO_DONE) == "Instance" and genv.QEYADA_INTRO_DONE:IsA("BindableEvent") then
                genv.QEYADA_INTRO_DONE:Fire(true)
        end
end

task.spawn(function()
        local ok, err = pcall(function()
                status.Text = "QEYADA :: fetching video"
                local videoB64 = fetchChunks(CONFIG.VIDEO_PREFIX, CONFIG.VIDEO_CHUNKS)
                status.Text = "QEYADA :: fetching audio"
                local audioB64 = fetchChunks(CONFIG.AUDIO_PREFIX, CONFIG.AUDIO_CHUNKS)

                status.Text = "QEYADA :: decoding"
                local videoBytes = b64decode(videoB64)
                local audioBytes = b64decode(audioB64)
                if #videoBytes < 10000 or #audioBytes < 1000 then
                        error("decode produced suspicious size: video=" .. #videoBytes .. " audio=" .. #audioBytes)
                end

                status.Text = "QEYADA :: preparing assets"
                writefile(CONFIG.VIDEO_FILE, videoBytes)
                writefile(CONFIG.AUDIO_FILE, audioBytes)
                local videoId = getcustomasset(CONFIG.VIDEO_FILE)
                local audioId = getcustomasset(CONFIG.AUDIO_FILE)
                if not videoId or videoId == "" then
                        error("getcustomasset returned nothing for video")
                end

                video.VideoId = videoId
                local sound = Instance.new("Sound")
                sound.Name = "IntroAudio"
                sound.SoundId = audioId
                sound.Volume = 1
                sound.Parent = video

                -- poll for metadata load (safer than relying on a Loaded signal)
                for _ = 1, 120 do
                        if typeof(video.TimeLength) == "number" and video.TimeLength > 0 then
                                break
                        end
                        task.wait(0.1)
                end
                status.Visible = false
                video.Visible = true
                video:Play()

                local dur = video.TimeLength
                if typeof(dur) ~= "number" or dur <= 0 then
                        dur = 8
                end
                video.Ended:Connect(finish)
                task.delay(dur + 3, function()
                        if not finished and not video.IsPlaying then
                                finish()
                        end
                end)
        end)

        if not ok then
                warn("[QEYADA INTRO] " .. tostring(err))
                finished = true
                pcall(function() gui:Destroy() end)
                makeErrorGui(tostring(err))
        end
end)

print("[QEYADA INTRO] v1 running — QEYADA_INTRO_STOP() to cancel")
