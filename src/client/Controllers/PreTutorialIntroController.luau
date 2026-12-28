--!strict
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Intro = require(game:GetService("ReplicatedStorage").Shared.Constants.PreTutorialIntro)

local Controller = {}
local RENDER_STEP = "PreTutorialIntro"
local function ease(t: number): number
    local u = math.clamp(t, 0, 1)
    return u * u * (3 - 2 * u)
end

-- Anchoring can leave Animate playing its fall loop until physics resumes.
local function holdIdle(character: Model): AnimationTrack?
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
    if not humanoid or not animator then
        return nil
    end
    local animate = character:FindFirstChild("Animate")
    local idle = animate and animate:FindFirstChild("idle")
    local animation = idle and idle:FindFirstChildOfClass("Animation")
    if not animation then
        animation = Instance.new("Animation")
        animation.AnimationId = if humanoid.RigType == Enum.HumanoidRigType.R6
            then "rbxassetid://180435571"
            else "rbxassetid://507766666"
    end
    local track = animator:LoadAnimation(animation)
    track.Priority = Enum.AnimationPriority.Action
    track.Looped = true
    track:Play(0.1)
    return track
end

local function buildComic(layer: ScreenGui)
    local page = Instance.new("ImageLabel")
    page.Name, page.Size = "OpeningComic", UDim2.fromScale(1, 1)
    page.BackgroundColor3, page.BorderSizePixel = Color3.new(1, 1, 1), 0
    page.ScaleType = Enum.ScaleType.Crop
    page.Active = true
    page.Parent = layer

    local label = Instance.new("TextLabel")
    label.Size, label.Position = UDim2.fromScale(1, 0.13), UDim2.fromScale(0, 0.87)
    label.BackgroundColor3, label.BorderSizePixel = page.BackgroundColor3, 0
    label.Font, label.TextScaled = Enum.Font.FredokaOne, true
    label.Parent = page
    local size = Instance.new("UITextSizeConstraint")
    size.MaxTextSize = 42
    size.Parent = label

    -- Advance on server time even if a texture is still loading.
    local shown = 0
    return function(elapsed: number)
        page.Visible = elapsed < Intro.DropAt
        if not page.Visible then
            return
        end
        local target = 1
        local start = 0
        for index, beat in Intro.Comic do
            if elapsed < start then
                break
            end
            target = index
            start += beat.Seconds
        end
        if target ~= shown then
            local beat = Intro.Comic[target]
            page.Image = beat.Image
            label.Text = beat.Text or ""
            label.Visible = beat.Text ~= nil
            label.TextColor3 = if beat.Panel == 2 then Color3.fromRGB(204, 30, 49) else Color3.fromRGB(18, 14, 23)
            shown = target
        end
    end
end

local MIST_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local EXIT_SECONDS = 1.4
local CAPTION_DELAY = 0.85

-- Start below the avatar looking back into the vortex. Match both position
-- and velocity of the normal chase shot as the arc finishes.
local function exitShot(offset: Vector3, seconds: number): (Vector3, number)
    local arc = ease(seconds / EXIT_SECONDS)
    local pull = ease(seconds / 0.95)
    local relative = offset - Vector3.yAxis
    local radius = 7 + (relative.Magnitude - 7) * pull
    local pitch = math.rad(-63) * (1 - arc) + math.atan2(relative.Y, relative.Z) * arc
    local yaw = math.rad(-38) * (1 - arc)
    local horizontal = radius * math.cos(pitch)
    local eye = Vector3.new(horizontal * math.sin(yaw), 1 + radius * math.sin(pitch), horizontal * math.cos(yaw))
    return eye, math.rad(9) * (1 - arc)
end

local function buildMist(layer: ScreenGui)
    local veil = Instance.new("Frame")
    veil.Name = "Vortex"
    veil.Size = UDim2.fromScale(1, 1)
    veil.BackgroundColor3 = Color3.fromRGB(5, 2, 12)
    veil.BorderSizePixel = 0
    veil.ZIndex = 3
    veil.Parent = layer

    local clouds: { ImageLabel } = {}
    for i = 1, 6 do
        local cloud = Instance.new("ImageLabel")
        cloud.BackgroundTransparency = 1
        cloud.AnchorPoint = Vector2.new(0.5, 0.5)
        cloud.Size = UDim2.fromScale(1.15, 1.15)
        cloud.Image = MIST_TEXTURE
        cloud.ImageColor3 = if i % 2 == 0 then Color3.fromRGB(80, 32, 126) else Color3.fromRGB(27, 14, 51)
        cloud.ZIndex = 4
        cloud.Parent = veil
        table.insert(clouds, cloud)
    end

    return function(seconds: number)
        veil.Visible = seconds > -0.22 and seconds < 1
        if not veil.Visible then
            return
        end
        local cover = ease((seconds + 0.22) / 0.22)
        veil.BackgroundTransparency = 1 - cover * (1 - ease(seconds / 0.62))
        local burst = ease(seconds)
        for i, cloud in clouds do
            local angle = i * math.pi / 3 + 1.2 * burst
            local radius = 0.18 + (0.56 + 0.04 * i) * burst
            cloud.Position = UDim2.fromScale(0.5 + radius * math.cos(angle), 0.5 + radius * math.sin(angle))
            cloud.Rotation = 60 * i + 85 * burst
            cloud.ImageTransparency = 1 - 0.72 * cover * (1 - burst)
        end
    end
end

local function buildOverlay(playerGui: PlayerGui)
    local layer = Instance.new("ScreenGui")
    layer.Name, layer.DisplayOrder, layer.ResetOnSpawn = "PreTutorialIntro", 75, false
    layer.ScreenInsets = Enum.ScreenInsets.None
    layer.ClipToDeviceSafeArea = false

    local renderComic = buildComic(layer)
    local renderMist = buildMist(layer)
    local streaks = {}
    local random = Random.new(741)
    for index = 1, 18 do
        local angle = (index + random:NextNumber(-0.35, 0.35)) * math.pi * 2 / 18
        local frame = Instance.new("Frame")
        frame.AnchorPoint, frame.BorderSizePixel = Vector2.new(0.5, 0.5), 0
        frame.BackgroundColor3 = Color3.fromRGB(235, 247, 255)
        frame.Visible = false
        frame.Parent = layer
        table.insert(streaks, { Frame = frame, Angle = angle, Phase = random:NextNumber() })
    end

    local caption = Instance.new("TextLabel")
    caption.ZIndex = 2
    caption.Name, caption.AutoLocalize = "Caption", false
    caption.AnchorPoint, caption.Position = Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.86)
    caption.Size, caption.BackgroundTransparency = UDim2.fromScale(0.86, 0.18), 1
    caption.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
    caption.TextScaled, caption.TextWrapped = true, true
    caption.Text, caption.MaxVisibleGraphemes = Intro.FallCaption, 0
    caption.TextColor3 = Color3.new(1, 1, 1)
    caption.Visible = false
    caption.Parent = layer

    local size = Instance.new("UITextSizeConstraint")
    size.MaxTextSize = 48
    size.Parent = caption

    local stroke = Instance.new("UIStroke")
    stroke.Color, stroke.Thickness = Color3.fromRGB(16, 13, 15), 3
    stroke.Parent = caption

    layer.Parent = playerGui
    return layer, renderComic, renderMist, caption, streaks
end

local function landingDust(character: Model, landing: Vector3)
    local ray = RaycastParams.new()
    ray.FilterDescendantsInstances = { character }
    ray.RespectCanCollide = true
    local ground = workspace:Raycast(landing, Vector3.new(0, -9, 0), ray)
    local anchor = Instance.new("Part")
    anchor.Size, anchor.Transparency = Vector3.one, 1
    anchor.Anchored, anchor.CanTouch, anchor.CanQuery, anchor.CanCollide = true, false, false, false
    anchor.Position = if ground then ground.Position + Vector3.new(0, 0.1, 0) else landing - Vector3.new(0, 2.5, 0)
    anchor.Parent = workspace
    local dust = Instance.new("ParticleEmitter")
    dust.Enabled, dust.Rate = false, 0
    dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
    dust.Color = ColorSequence.new(Color3.fromRGB(255, 226, 177))
    dust.Transparency = NumberSequence.new(0.35, 1)
    dust.Size = NumberSequence.new(1, 4)
    dust.Lifetime, dust.Speed = NumberRange.new(0.32, 0.58), NumberRange.new(10, 17)
    dust.SpreadAngle = Vector2.new(180, 180)
    dust.Acceleration, dust.Drag = Vector3.new(0, 5, 0), 4
    dust.Parent = anchor
    dust:Emit(22)
    Debris:AddItem(anchor, 1)
end

function Controller.Init()
    local player = Players.LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
    local function cue(name: string, id: string, volume: number): Sound
        local sound = Instance.new("Sound")
        sound.Name, sound.SoundId, sound.Volume = name, id, volume
        sound.Parent = SoundService
        return sound
    end
    local wind = cue("IntroWind", Intro.WindSoundId, 0)
    wind.Looped = true
    local chime = cue("BlenderReveal", Intro.RevealSoundId, 0.4)
    chime.PlaybackSpeed = 1.25
    local jingle = if Intro.GameplayJingleId ~= "" then cue("SmoothieStart", Intro.GameplayJingleId, 0.5) else nil
    local impact = Instance.new("Sound")
    impact.Name, impact.SoundId, impact.Volume = "IntroLandingThud", Intro.LandingSoundId, 0.48
    impact.Parent = SoundService
    task.spawn(function()
        local assets: { Instance | string } = { impact, wind, chime, MIST_TEXTURE }
        if jingle then
            table.insert(assets, jingle)
        end
        for _, beat in Intro.Comic do
            table.insert(assets, beat.Image)
        end
        pcall(function()
            ContentProvider:PreloadAsync(assets)
        end)
    end)

    local activeCharacter: Model? = nil
    local attributeConnection: RBXScriptConnection? = nil
    local stop: (() -> ())? = nil

    local function tryStart(character: Model)
        local start = character:GetAttribute(Intro.StartAttribute)
        local origin = character:GetAttribute(Intro.OriginAttribute)
        local landing = character:GetAttribute(Intro.LandingAttribute)
        local root = character:FindFirstChild("HumanoidRootPart")
        local camera = workspace.CurrentCamera
        if
            stop
            or activeCharacter ~= character
            or player.Character ~= character
            or not camera
            or not root
            or not root:IsA("BasePart")
            or type(start) ~= "number"
            or typeof(origin) ~= "Vector3"
            or typeof(landing) ~= "CFrame"
            or workspace:GetServerTimeNow() - start >= Intro.LandAt
        then
            return
        end

        local layer, renderComic, renderMist, caption, streaks = buildOverlay(playerGui)
        local landed, revealed, windStarted = false, false, false
        local previousCameraType = camera.CameraType
        local pivotOffset = root.CFrame:ToObjectSpace(character:GetPivot())
        local airborneOffset = Vector3.new(0, 8, 20)
        local touchdownOffset = Vector3.new(0, 3, 17)
        local revealOffset = Vector3.new(-10, -1.25, 19)
        local gameplayOffset = Vector3.new(0, 4, 11)
        local idleTrack: AnimationTrack? = nil
        camera.CameraType = Enum.CameraType.Scriptable

        local function render(elapsed: number)
            local progress = Intro.DropProgress(elapsed)
            -- Face the market through touchdown, then turn back toward the plot.
            local groundedTime = elapsed - Intro.LandAt
            local turn = ease((elapsed - Intro.TurnAt) / (Intro.PanAt - Intro.TurnAt))
            local zoom = ease((elapsed - Intro.ZoomAt) / (Intro.FinishAt - Intro.ZoomAt))
            local yaw = math.pi * (1 - turn)
            local facing = landing * CFrame.Angles(0, yaw, 0)
            local at = Intro.RootFrame(origin, facing, elapsed)
            -- Animate the anchored avatar and its camera in one render frame.
            character:PivotTo(at * pivotOffset)
            local low = ease((elapsed - Intro.PanAt) / (Intro.RevealAt - Intro.PanAt))
            local offset = airborneOffset:Lerp(touchdownOffset, ease(progress))
            offset = offset:Lerp(revealOffset, low):Lerp(gameplayOffset, zoom)
            local seconds = elapsed - Intro.DropAt
            local bank = 0
            if seconds < EXIT_SECONDS then
                offset, bank = exitShot(offset, seconds)
            end
            local reveal = low * (1 - zoom)
            local aim = at.Position + facing:VectorToWorldSpace(Vector3.new(-5 * reveal, 1 + 2 * reveal, -6 * reveal))
            local eye = at.Position + facing:VectorToWorldSpace(offset)
            camera.CFrame = CFrame.lookAt(eye, aim) * CFrame.Angles(0, 0, bank)
            if groundedTime >= 0 and groundedTime < 0.22 then
                local shake = math.sin(groundedTime * 85) * (1 - groundedTime / 0.22) ^ 2
                camera.CFrame *= CFrame.new(0, 0.24 * shake, 0)
            end
            camera.Focus = CFrame.new(aim)
            renderComic(elapsed)
            renderMist(seconds)
            caption.Visible = (seconds >= CAPTION_DELAY and elapsed < Intro.LandAt) or elapsed >= Intro.PunchlineAt

            local falling = progress > 0 and progress < 1
            if falling then
                wind.Volume = 0.06 + 0.52 * progress ^ 2
                wind.PlaybackSpeed = 0.8 + 0.5 * progress
                if not windStarted then
                    windStarted = true
                    wind:Play()
                end
            end
            local speed = math.sin(progress * math.pi) ^ 0.55
            for _, streak in streaks do
                local frame = streak.Frame
                frame.Visible = falling
                if falling then
                    local angle = streak.Angle
                    local travel = ((elapsed - Intro.DropAt) * (0.45 + speed) + streak.Phase) % 1
                    local radius = 0.22 + travel * 0.48
                    frame.Position = UDim2.fromScale(0.5 + math.cos(angle) * radius, 0.5 + math.sin(angle) * radius)
                    frame.Rotation = math.deg(
                        math.atan2(math.sin(angle) * layer.AbsoluteSize.Y, math.cos(angle) * layer.AbsoluteSize.X)
                    )
                    frame.Size = UDim2.fromOffset(12 + travel * 42, 2)
                    frame.BackgroundTransparency = 1 - speed * math.sin(travel * math.pi) * 0.58
                end
            end

            if elapsed >= Intro.LandAt and not landed then
                landed = true
                wind:Stop()
                local ok, track = pcall(holdIdle, character)
                if ok then
                    idleTrack = track
                end
                landingDust(character, landing.Position)
                impact:Play()
            end
            if elapsed >= Intro.RevealAt and not revealed then
                revealed = true
                chime:Play()
                caption.Text = Intro.LandingCaption
                caption.TextColor3 = Color3.fromRGB(255, 218, 131)
            end
            local captionStart = if revealed then Intro.PunchlineAt else Intro.DropAt + CAPTION_DELAY
            caption.MaxVisibleGraphemes = math.max(0, math.floor((elapsed - captionStart) * Intro.GraphemesPerSecond))
        end

        stop = function()
            RunService:UnbindFromRenderStep(RENDER_STEP)
            if idleTrack then
                idleTrack:Stop(0.12)
                idleTrack:Destroy()
                idleTrack = nil
            end
            wind:Stop()
            chime:Stop()
            impact:Stop()
            layer:Destroy()
            if camera.CameraType == Enum.CameraType.Scriptable then
                camera.CameraType = previousCameraType
            end
            stop = nil
        end

        render(workspace:GetServerTimeNow() - start)
        RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, function()
            local elapsed = workspace:GetServerTimeNow() - start
            if
                player.Character ~= character
                or not root:IsDescendantOf(character)
                or workspace.CurrentCamera ~= camera
                or character:GetAttribute(Intro.StartAttribute) == nil
                or elapsed >= Intro.FinishAt
            then
                if elapsed >= Intro.FinishAt and jingle and player.Character == character
                    and workspace.CurrentCamera == camera and player:GetAttribute("MusicEnabled") ~= false
                then
                    local volume = player:GetAttribute("MusicVolume")
                    jingle.Volume = if type(volume) == "number" then volume * 0.7 else 0.49
                    jingle:Play()
                end
                if stop then
                    stop()
                end
                return
            end
            render(elapsed)
        end)
    end

    local function clearCharacter()
        activeCharacter = nil
        if attributeConnection then
            attributeConnection:Disconnect()
            attributeConnection = nil
        end
        if stop then
            stop()
        end
    end

    local function observe(character: Model)
        clearCharacter()
        activeCharacter = character
        attributeConnection = character.AttributeChanged:Connect(function(attribute)
            if
                attribute == Intro.StartAttribute
                or attribute == Intro.OriginAttribute
                or attribute == Intro.LandingAttribute
            then
                tryStart(character)
            end
        end)
        if character:FindFirstChild("HumanoidRootPart") then
            tryStart(character)
        else
            task.spawn(function()
                if character:WaitForChild("HumanoidRootPart", 5) then
                    tryStart(character)
                end
            end)
        end
    end

    player.CharacterAdded:Connect(observe)
    player.CharacterRemoving:Connect(function(character)
        if activeCharacter == character then
            clearCharacter()
        end
    end)
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
        if stop then
            stop()
        end
        if activeCharacter then
            tryStart(activeCharacter)
        end
    end)
    if player.Character then
        observe(player.Character)
    end
end

return Controller
