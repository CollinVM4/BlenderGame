--!strict
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Intro = require(game:GetService("ReplicatedStorage").Shared.Constants.PreTutorialIntro)

local Controller = {}
local RENDER_STEP = "PreTutorialIntro"

local function buildComic(layer: ScreenGui)
    local page = Instance.new("Frame")
    page.Name, page.Size = "OpeningComic", UDim2.fromScale(1, 1)
    page.BackgroundColor3, page.BorderSizePixel = Color3.fromRGB(18, 14, 23), 0
    page.Active = true
    page.Parent = layer

    local frames: { ImageLabel } = {}
    for index, beat in Intro.Comic do
        local frame = Instance.new("ImageLabel")
        frame.Name = "Panel" .. beat.Panel
        frame.AnchorPoint = Vector2.new(0.5, 0.5)
        local slot = beat.Panel - 1
        frame.Position = UDim2.fromScale(0.255 + (slot % 2) * 0.49, 0.255 + math.floor(slot / 2) * 0.49)
        frame.Size = UDim2.fromScale(0.475, 0.465)
        frame.BackgroundColor3, frame.BorderSizePixel = Color3.new(1, 1, 1), 0
        frame.Image, frame.ScaleType = beat.Image, Enum.ScaleType.Fit
        frame.Visible = false
        frame.Parent = page
        frames[index] = frame

        if beat.Text then
            local label = Instance.new("TextLabel")
            label.Size, label.Position = UDim2.fromScale(1, 0.23), UDim2.fromScale(0, 0.77)
            label.BackgroundColor3, label.BorderSizePixel = frame.BackgroundColor3, 0
            label.TextColor3 = if beat.Panel == 2 then Color3.fromRGB(204, 30, 49) else page.BackgroundColor3
            label.Font, label.TextScaled, label.Text = Enum.Font.FredokaOne, true, beat.Text
            label.Parent = frame
            local size = Instance.new("UITextSizeConstraint")
            size.MaxTextSize = 42
            size.Parent = label
        end
    end

    -- Use server time even on late joins. Keep the prior image until its replacement loads.
    local shown: { [number]: number } = {}
    return function(elapsed: number)
        page.Visible = elapsed < Intro.DropAt
        if not page.Visible then
            return
        end
        local start = 0
        for index, beat in Intro.Comic do
            if elapsed < start then
                break
            end
            local previous = shown[beat.Panel]
            local frame = frames[index]
            if not previous or (index > previous and frame.IsLoaded) then
                if previous then
                    frames[previous].Visible = false
                end
                frame.Visible = true
                shown[beat.Panel] = index
            end
            start += beat.Seconds
        end
    end
end

local function buildOverlay(playerGui: PlayerGui)
    local layer = Instance.new("ScreenGui")
    layer.Name, layer.DisplayOrder, layer.ResetOnSpawn = "PreTutorialIntro", 75, false
    layer.IgnoreGuiInset = true

    local renderComic = buildComic(layer)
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
    return layer, renderComic, caption, streaks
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
    local impact = Instance.new("Sound")
    impact.Name, impact.SoundId, impact.Volume = "IntroLandingThud", Intro.LandingSoundId, 0.48
    impact.Parent = SoundService
    task.spawn(function()
        local assets: { Instance | string } = { impact }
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

        local layer, renderComic, caption, streaks = buildOverlay(playerGui)
        local showingLandingCaption = false
        local previousCameraType = camera.CameraType
        local pivotOffset = root.CFrame:ToObjectSpace(character:GetPivot())
        local airborneOffset = landing:VectorToWorldSpace(Vector3.new(12, 8, 20))
        local landedOffset = landing:VectorToWorldSpace(Vector3.new(0, 6, 13))
        camera.CameraType = Enum.CameraType.Scriptable

        local function render(elapsed: number)
            local progress = Intro.DropProgress(elapsed)
            local at = Intro.RootFrame(origin, landing, elapsed)
            -- Animate the anchored avatar and its camera in one render frame.
            character:PivotTo(at * pivotOffset)
            local settle = progress * progress * (3 - 2 * progress)
            local aim = at.Position + Vector3.new(0, 1, 0)
            local eye = at.Position + airborneOffset:Lerp(landedOffset, settle)
            camera.CFrame = CFrame.lookAt(eye, aim)
            camera.Focus = CFrame.new(aim)
            renderComic(elapsed)
            caption.Visible = elapsed >= Intro.DropAt

            local falling = progress > 0 and progress < 1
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

            if elapsed >= Intro.LandAt and not showingLandingCaption then
                showingLandingCaption = true
                landingDust(character, landing.Position)
                impact:Play()
                caption.Text = Intro.LandingCaption
                caption.TextColor3 = Color3.fromRGB(255, 218, 131)
            end
            local captionStart = if showingLandingCaption then Intro.LandAt else Intro.DropAt
            caption.MaxVisibleGraphemes = math.max(0, math.floor((elapsed - captionStart) * Intro.GraphemesPerSecond))
        end

        stop = function()
            RunService:UnbindFromRenderStep(RENDER_STEP)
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
