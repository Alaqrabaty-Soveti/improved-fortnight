--[[ QEYADA INTRO PLAYER v2
        Plays the intro video + synced original audio, fully free hosting (GitHub raw).
        v2 fixes (after live test 28 Dec):
          1) VideoFrame property is  Video  (NOT VideoId) -> was the crash on device
          2) video re-encoded H.264 baseline (Roblox cannot decode HEVC)
          3) fast load: direct binary fetch in parallel + chunk fallback, hard timeouts
        Requires executor functions: game:HttpGet (or http_request), writefile, getcustomasset.
        Loader (unchanged):
        loadstring(game:HttpGet("https://raw.githubusercontent.com/Alaqrabaty-Soveti/improved-fortnight/main/QEYADA_INTRO.lua"))()
]]

local CONFIG = {
        BASE          = "https://raw.githubusercontent.com/Alaqrabaty-Soveti/improved-fortnight/main/",
        VIDEO_BINARY  = "assets/maisasamu_intro_h264.mp4",
        AUDIO_BINARY  = "assets/maisasamu_intro_audio.mp3",
        DATA_BASE     = "data/",
        VIDEO_PREFIX  = "vid_",
        AUDIO_PREFIX  = "aud_",
        VIDEO_CHUNKS  = 6,
        AUDIO_CHUNKS  = 1,
        VIDEO_FILE    = "qeyada_intro_video.mp4",
        AUDIO_FILE    = "qeyada_intro_audio.mp3",
        VIDEO_W       = 1280,
        VIDEO_H       = 720,
        FALLBACK_DUR  = 7.4,
        FETCH_TIMEOUT = 25,
        LOAD_TIMEOUT  = 15,
        FADE_OUT      = 0.9,
        FORCE_CHUNKS  = false, -- flip to true remotely if binary fetch fails on device
}

local Players  = game:GetService("Players")
local HttpSvc  = game:GetService("HttpService")
local TweenSvc = game:GetService("TweenService")
local localPlayer = Players.LocalPlayer
local playerGui   = localPlayer and localPlayer:WaitForChild("PlayerGui")

local genv = (typeof(getgenv) == "function" and getgenv()) or _G

if typeof(genv.QEYADA_INTRO_STOP) == "function" then
        pcall(genv.QEYADA_INTRO_STOP)
end

if not playerGui then
        warn("[QEYADA INTRO] no LocalPlayer / PlayerGui (Studio edit mode?)")
        return
end

if typeof(writefile) ~= "function" or typeof(getcustomasset) ~= "function" then
        warn("[QEYADA INTRO] executor missing writefile/getcustomasset")
        task.spawn(function()
                local g = Instance.new("ScreenGui")
                g.IgnoreGuiInset = true
                g.DisplayOrder = 999999
                local t = Instance.new("TextLabel")
                t.Size = UDim2.fromScale(1, 1)
                t.BackgroundColor3 = Color3.new(0, 0, 0)
                t.TextColor3 = Color3.fromRGB(255, 90, 90)
                t.Font = Enum.Font.GothamBold
                t.TextSize = 20
                t.Text = "QEYADA INTRO: your executor is missing writefile / getcustomasset"
                t.Parent = g
                g.Parent = playerGui
                task.wait(12)
                pcall(function() g:Destroy() end)
        end)
        return
end

------------------------------------------------------------------ UI (instant)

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

local barBack = Instance.new("Frame")
barBack.AnchorPoint = Vector2.new(0.5, 0.5)
barBack.Position = UDim2.fromScale(0.5, 0.56)
barBack.Size = UDim2.fromScale(0.42, 0)
barBack.Size = UDim2.new(0.42, 0, 0, 5)
barBack.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
barBack.BorderSizePixel = 0
barBack.ZIndex = 2
barBack.Parent = black

local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(0, 1)
barFill.BackgroundColor3 = Color3.fromRGB(196, 40, 28)
barFill.BorderSizePixel = 0
barFill.ZIndex = 3
barFill.Parent = barBack

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(0.5, 0.5)
status.Position = UDim2.fromScale(0.5, 0.5)
status.Size = UDim2.fromScale(0.7, 0.08)
status.BackgroundTransparency = 1
status.Font = Enum.Font.Gotham
status.TextSize = 16
status.TextColor3 = Color3.fromRGB(170, 170, 170)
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
video.ZIndex = 4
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

local sound = Instance.new("Sound")
sound.Name = "IntroAudio"
sound.Volume = 1
sound.Parent = gui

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

genv.QEYADA_INTRO_STOP = function()
        pcall(function() gui:Destroy() end)
end

-- smooth progress: target set by loader, eased in a heartbeat loop
local progTarget, progShow = 0, 0
local function setProgress(p, text)
        progTarget = math.clamp(p, 0, 1)
        if text then status.Text = text end
end

task.spawn(function()
        while gui.Parent do
                progShow += (progTarget - progShow) * 0.18
                if math.abs(progTarget - progShow) < 0.005 then progShow = progTarget end
                barFill.Size = UDim2.fromScale(progShow, 1)
                task.wait(0.03)
        end
end)

local function makeErrorGui(msg)
        local g = Instance.new("ScreenGui")
        g.Name = "QEYADA_INTRO_ERR"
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
        txt.TextWrapped = true
        txt.TextColor3 = Color3.fromRGB(255, 80, 80)
        txt.Text = "QEYADA INTRO ERROR: " .. tostring(msg)
        txt.Parent = bg
        local hint = Instance.new("TextLabel")
        hint.Size = UDim2.fromScale(0.9, 0.08)
        hint.Position = UDim2.fromScale(0.05, 0.72)
        hint.BackgroundTransparency = 1
        hint.Font = Enum.Font.Gotham
        hint.TextSize = 14
        hint.TextWrapped = true
        hint.TextColor3 = Color3.fromRGB(150, 150, 150)
        hint.Text = "Send a screenshot of this to QEYADA"
        hint.Parent = bg
        g.Parent = playerGui
        task.delay(15, function() pcall(function() g:Destroy() end) end)
        return g
end

------------------------------------------------------------------ base64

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
                out[oi] = char(n // 16 % 256)
        elseif rem == 2 then
                local a = LUT[s:byte(i)] or 0
                local b = LUT[s:byte(i + 1)] or 0
                local n = a * 64 + b
                oi += 1
                out[oi] = char(n // 16 % 256)
        end
        return table.concat(out, "", 1, oi)
end

------------------------------------------------------------------ network

local requestFn = nil
if typeof(http_request) == "function" then
        requestFn = http_request
elseif typeof(request) == "function" then
        requestFn = request
elseif typeof(httpRequest) == "function" then
        requestFn = httpRequest
end

local function httpGetRaw(url)
        -- game:HttpGet worked on device (v1 test), keep it first
        local ok, data = pcall(function()
                return game:HttpGet(url)
        end)
        if ok and typeof(data) == "string" and #data > 0 then
                return data
        end
        if requestFn then
                local ok2, res = pcall(function()
                        return requestFn({ Url = url, Method = "GET" })
                end)
                if ok2 then
                        if typeof(res) == "string" then
                                return res
                        elseif typeof(res) == "table" and typeof(res.Body) == "string" then
                                return res.Body
                        end
                end
        end
        local ok3, data3 = pcall(function()
                return HttpSvc:GetAsync(url)
        end)
        if ok3 and typeof(data3) == "string" then
                return data3
        end
        error("HttpGet failed: " .. url)
end

-- fetch a list of urls in parallel, returns array of results (nil on failure)
local function fetchParallel(urls, timeout, onDoneCount)
        local results = table.create(#urls)
        local done = 0
        local firstErr = nil
        for i, url in ipairs(urls) do
                task.spawn(function()
                        local ok, data = pcall(httpGetRaw, url)
                        if ok and typeof(data) == "string" and #data > 16 then
                                results[i] = data
                        else
                                firstErr = firstErr or (url .. " -> " .. tostring(data))
                        end
                        done += 1
                        if onDoneCount then pcall(onDoneCount, done, #urls) end
                end)
        end
        local t0 = os.clock()
        while done < #urls and os.clock() - t0 < timeout do
                task.wait(0.05)
        end
        if done < #urls then
                error("download timeout (" .. done .. "/" .. #urls .. ") last error: " .. tostring(firstErr))
        end
        for i = 1, #urls do
                if typeof(results[i]) ~= "string" then
                        error("download failed: " .. tostring(firstErr or ("item " .. i)))
                end
        end
        return results
end

local function looksLikeMp4(b)
        return typeof(b) == "string" and #b > 500000 and b:sub(5, 8) == "ftyp"
end

local function looksLikeMp3(b)
        if typeof(b) ~= "string" or #b < 50000 then
                return false
        end
        return b:sub(1, 3) == "ID3" or (b:byte(1) == 0xFF and b:byte(2) >= 0xE0)
end

local function fetchBinaryPath()
        setProgress(0.02, "QEYADA :: downloading video")
        local results = fetchParallel(
                { CONFIG.BASE .. CONFIG.VIDEO_BINARY, CONFIG.BASE .. CONFIG.AUDIO_BINARY },
                CONFIG.FETCH_TIMEOUT
        )
        local vb, ab = results[1], results[2]
        if not looksLikeMp4(vb) then
                error("binary video invalid (size=" .. (vb and #vb or 0) .. ")")
        end
        if not looksLikeMp3(ab) then
                error("binary audio invalid (size=" .. (ab and #ab or 0) .. ")")
        end
        setProgress(0.9, "QEYADA :: preparing")
        return vb, ab
end

local function fetchChunkPath()
        local urls = table.create(CONFIG.VIDEO_CHUNKS + CONFIG.AUDIO_CHUNKS)
        for i = 1, CONFIG.VIDEO_CHUNKS do
                urls[#urls + 1] = CONFIG.BASE .. CONFIG.DATA_BASE .. CONFIG.VIDEO_PREFIX .. string.format("%02d", i) .. ".txt"
        end
        for i = 1, CONFIG.AUDIO_CHUNKS do
                urls[#urls + 1] = CONFIG.BASE .. CONFIG.DATA_BASE .. CONFIG.AUDIO_PREFIX .. string.format("%02d", i) .. ".txt"
        end
        local results = fetchParallel(urls, CONFIG.FETCH_TIMEOUT + 10, function(d, total)
                setProgress(0.02 + 0.85 * (d / total), "QEYADA :: loading " .. d .. "/" .. total)
        end)
        local videoB64, audioB64 = {}, {}
        for i = 1, CONFIG.VIDEO_CHUNKS do
                videoB64[#videoB64 + 1] = results[i]
        end
        for i = 1, CONFIG.AUDIO_CHUNKS do
                audioB64[#audioB64 + 1] = results[CONFIG.VIDEO_CHUNKS + i]
        end
        setProgress(0.9, "QEYADA :: decoding")
        local vb = b64decode(table.concat(videoB64))
        local ab = b64decode(table.concat(audioB64))
        if not looksLikeMp4(vb) then
                error("decoded video invalid (size=" .. #vb .. ")")
        end
        if not looksLikeMp3(ab) then
                error("decoded audio invalid (size=" .. #ab .. ")")
        end
        return vb, ab
end

------------------------------------------------------------------ playback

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
        pcall(function()
                if typeof(delfile) == "function" then
                        delfile(CONFIG.VIDEO_FILE)
                        delfile(CONFIG.AUDIO_FILE)
                end
        end)
        print("[QEYADA INTRO] finished")
        if typeof(genv.QEYADA_INTRO_DONE) == "Instance" and genv.QEYADA_INTRO_DONE:IsA("BindableEvent") then
                genv.QEYADA_INTRO_DONE:Fire(true)
        end
end

local function runIntro()
        local vb, ab
        if not CONFIG.FORCE_CHUNKS then
                local ok, a, b = pcall(fetchBinaryPath)
                if ok then
                        vb, ab = a, b
                else
                        warn("[QEYADA INTRO] binary path failed, using chunks: " .. tostring(a))
                end
        end
        if not vb then
                vb, ab = fetchChunkPath()
        end

        setProgress(0.95, "QEYADA :: starting")
        writefile(CONFIG.VIDEO_FILE, vb)
        writefile(CONFIG.AUDIO_FILE, ab)
        local videoId = getcustomasset(CONFIG.VIDEO_FILE)
        local audioId = getcustomasset(CONFIG.AUDIO_FILE)
        if typeof(videoId) ~= "string" or videoId == "" then
                error("getcustomasset returned nothing for video")
        end
        if typeof(audioId) ~= "string" or audioId == "" then
                error("getcustomasset returned nothing for audio")
        end

        -- NOTE: property is  Video  (VideoId does not exist on VideoFrame)
        video.Video = videoId
        sound.SoundId = audioId

        setProgress(1, "QEYADA :: buffering")
        local t0 = os.clock()
        while not video.IsLoaded and video.TimeLength <= 0 and os.clock() - t0 < CONFIG.LOAD_TIMEOUT do
                task.wait(0.1)
        end
        if not video.IsLoaded and video.TimeLength <= 0 then
                error("video did not load in " .. CONFIG.LOAD_TIMEOUT .. "s (codec/format rejected by Roblox)")
        end

        status.Visible = false
        barBack.Visible = false
        video.Visible = true

        local dur = video.TimeLength
        if typeof(dur) ~= "number" or dur <= 0 then
                dur = CONFIG.FALLBACK_DUR
        end

        sound.TimePosition = 0
        video.TimePosition = 0
        video:Play()
        sound:Play()

        -- non-fatal audio check
        task.delay(3, function()
                pcall(function()
                        if not sound.IsLoaded and sound.TimeLength <= 0 then
                                print("[QEYADA INTRO] audio asset failed to load (video still running)")
                        end
                end)
        end)

        video.Ended:Connect(finish)
        task.delay(dur + 4, function()
                if not finished and not video.IsPlaying then
                        finish()
                end
        end)
end

task.spawn(function()
        local ok, err = pcall(runIntro)
        if not ok then
                warn("[QEYADA INTRO] " .. tostring(err))
                finished = true
                pcall(function() gui:Destroy() end)
                local execName = ""
                if typeof(identifyexecutor) == "function" then
                        pcall(function()
                                execName = tostring(identifyexecutor())
                        end)
                end
                makeErrorGui(tostring(err) .. (execName ~= "" and ("  [" .. execName .. "]") or ""))
        end
end)

print("[QEYADA INTRO] v2 running - QEYADA_INTRO_STOP() to cancel")
