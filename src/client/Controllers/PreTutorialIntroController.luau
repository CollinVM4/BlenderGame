--!strict
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Intro = require(game:GetService("ReplicatedStorage").Shared.Constants.PreTutorialIntro)
local Music = require(script.Parent.MusicController)
local CheckoutView = require(script.Parent.Parent.UI.PreTutorialCheckout)

local Controller = {}
local RENDER_STEP = "PreTutorialIntro"
local random = Random.new(741)
local gold = Color3.fromRGB(255, 218, 131)

local function sound(name: string, id: string, volume: number, looped: boolean): Sound
    local cue = Instance.new("Sound")
    cue.Name, cue.SoundId, cue.Volume, cue.Looped = name, id, volume, looped
    cue.Parent = SoundService
    return cue
end

local function buildOverlay(playerGui: PlayerGui)
    local layer = Instance.new("ScreenGui")
    layer.Name, layer.DisplayOrder, layer.ResetOnSpawn = "PreTutorialIntro", 75, false
    layer.AutoLocalize = false
    layer.IgnoreGuiInset = true
    local veil = Instance.new("Frame")
    veil.Name, veil.Size, veil.Active = "Vignette", UDim2.fromScale(1, 1), true
    veil.BackgroundColor3, veil.BorderSizePixel = Color3.fromRGB(9, 13, 21), 0
    veil.Parent = layer
    local gradient = Instance.new("UIGradient")
    gradient.Rotation = 90
    gradient.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.1),
        NumberSequenceKeypoint.new(0.25, 0.8),
        NumberSequenceKeypoint.new(0.55, 1),
        NumberSequenceKeypoint.new(0.84, 0.12),
        NumberSequenceKeypoint.new(1, 0),
    })
    gradient.Parent = veil

    local streaks = {}
    for index = 1, 18 do
        local angle = (index + random:NextNumber(-0.35, 0.35)) * math.pi * 2 / 18
        local frame = Instance.new("Frame")
        frame.AnchorPoint, frame.BorderSizePixel = Vector2.new(0.5, 0.5), 0
        frame.BackgroundColor3, frame.BackgroundTransparency = Color3.fromRGB(235, 247, 255), 1
        frame.Parent = layer
        table.insert(streaks, { Frame = frame, Angle = angle, Phase = random:NextNumber() })
    end

    local line = Instance.new("TextLabel")
    line.Name = "Story"
    line.AnchorPoint, line.Position = Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0.86)
    line.Size, line.BackgroundTransparency = UDim2.fromScale(0.86, 0.2), 1
    line.Text = ""
    line.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
    line.TextScaled, line.TextWrapped = true, true
    line.TextColor3, line.MaxVisibleGraphemes = Color3.new(1, 1, 1), 0
    line.Parent = layer
    local stroke = Instance.new("UIStroke")
    stroke.Color, stroke.Thickness = Color3.fromRGB(16, 13, 15), 3
    stroke.Parent = line
    local size = Instance.new("UITextSizeConstraint")
    size.MaxTextSize = 48
    size.Parent = line
    layer.Parent = playerGui
    return layer, veil, line, stroke, streaks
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
    local typing = sound("IntroTypewriter", Intro.TypewriterId, 0.32, true)
    local impact = sound("IntroImpact", Intro.LandingId, 0.48, false)
    local music = sound("IntroMusic", Intro.MusicId, 0, false)
    local checkoutCues = {
        { At = Intro.Checkout.DeclinedAt, Sound = sound("CheckoutDeclined", Intro.Checkout.DeclineId, 0.28, false) },
        { At = Intro.Checkout.TapAt, Sound = sound("CheckoutTap", Intro.Checkout.TapId, 0.24, false) },
        { At = Intro.Checkout.ConfirmedAt, Sound = sound("CheckoutConfirmed", Intro.Checkout.ConfirmId, 0.3, false) },
    }
    task.spawn(function()
        local assets: { Instance | string } = { typing, impact, music }
        for _, cue in checkoutCues do
            table.insert(assets, cue.Sound)
        end
        for _, uri in Intro.Checkout.Artwork do
            if type(uri) == "string" and uri ~= "" then
                table.insert(assets, uri)
            end
        end
        pcall(function()
            ContentProvider:PreloadAsync(assets)
        end)
    end)

    local function setTyping(wanted: boolean)
        if wanted and not typing.IsPlaying then
            typing:Play()
        elseif not wanted and typing.IsPlaying then
            typing:Stop()
        end
    end

    local activeCharacter: Model? = nil
    local attributeConnection: RBXScriptConnection? = nil
    local stop: (() -> ())? = nil

    local function tryStart(character: Model)
        local start = character:GetAttribute(Intro.StartAttribute)
        local origin = character:GetAttribute(Intro.OriginAttribute)
        local landing = character:GetAttribute(Intro.LandingAttribute)
        local camera = workspace.CurrentCamera
        if
            stop
            or player.Character ~= character
            or not camera
            or type(start) ~= "number"
            or typeof(origin) ~= "Vector3"
            or typeof(landing) ~= "CFrame"
            or workspace:GetServerTimeNow() - start >= Intro.LandAt
        then
            return
        end
        local layer, veil, line, stroke, streaks = buildOverlay(playerGui)
        local updateCheckout = CheckoutView.Create(layer)
        local nextCheckoutCue = 1
        local previousType, previousFov = camera.CameraType, camera.FieldOfView
        camera.CameraType = Enum.CameraType.Scriptable
        local beatIndex, graphemeCount = 0, 0
        local landed = false
        stop = function()
            RunService:UnbindFromRenderStep(RENDER_STEP)
            typing:Stop()
            for _, cue in checkoutCues do
                cue.Sound:Stop()
            end
            layer:Destroy()
            if camera.CameraType == Enum.CameraType.Scriptable then
                camera.FieldOfView = previousFov
                camera.CameraType = previousType
            end
            stop = nil
        end

        RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, function()
            local elapsed = workspace:GetServerTimeNow() - start
            if
                player.Character ~= character
                or workspace.CurrentCamera ~= camera
                or character:GetAttribute(Intro.StartAttribute) == nil
                or elapsed >= Intro.FinishAt
            then
                if stop then
                    stop()
                end
                return
            end

            local checkoutTyping = updateCheckout(elapsed)
            if elapsed < Intro.DropAt then
                local cue = checkoutCues[nextCheckoutCue]
                while cue and elapsed >= cue.At do
                    if elapsed - cue.At < 0.2 then
                        cue.Sound:Play()
                    end
                    nextCheckoutCue += 1
                    cue = checkoutCues[nextCheckoutCue]
                end
                setTyping(checkoutTyping)
                return
            end

            local progress = Intro.DropProgress(elapsed)
            local at = Intro.RootFrame(origin, landing, elapsed)
            local settle = math.clamp((progress - 0.68) / 0.32, 0, 1)
            local impactAge = elapsed - Intro.LandAt
            local bump = if impactAge >= 0 then math.max(0, 1 - impactAge / 0.36) else 0
            local roll = math.rad(-7 * math.sin(progress * math.pi) + math.sin(impactAge * 34) * bump * 2)
            local cameraOffset = Vector3.new(13, 9, 21):Lerp(Vector3.new(0, 6, 13), settle)
            local aim = at.Position + Vector3.new(0, -7 + settle * 8, 0)
            local eye = at.Position
                + landing:VectorToWorldSpace(cameraOffset)
                + Vector3.new(0, bump * math.sin(impactAge * 44) * 0.9, 0)
            camera.CFrame = CFrame.lookAt(eye, aim) * CFrame.Angles(0, 0, roll)
            camera.Focus = CFrame.new(aim)
            camera.FieldOfView = previousFov + 12 * math.sin(progress * math.pi) ^ 2

            local fade = math.clamp((elapsed - (Intro.FinishAt - 0.32)) / 0.32, 0, 1)
            veil.BackgroundTransparency = 0.14 + 0.86 * fade
            line.TextTransparency, stroke.Transparency = fade, fade
            local speed = math.sin(progress * math.pi) ^ 0.55
            for _, streak in streaks do
                local angle = streak.Angle
                local travel = (elapsed * (0.45 + speed) + streak.Phase) % 1
                local radius = 0.22 + travel * 0.48
                streak.Frame.Position = UDim2.fromScale(0.5 + math.cos(angle) * radius, 0.5 + math.sin(angle) * radius)
                streak.Frame.Rotation =
                    math.deg(math.atan2(math.sin(angle) * layer.AbsoluteSize.Y, math.cos(angle) * layer.AbsoluteSize.X))
                streak.Frame.Size = UDim2.fromOffset(12 + travel * 42, 2)
                streak.Frame.BackgroundTransparency = 1 - speed * math.sin(travel * math.pi) * 0.58
            end

            if elapsed >= Intro.LandAt and not landed then
                landed = true
                landingDust(character, landing.Position)
                impact:Play()
                if Music.IsEnabled() then
                    music.Volume = Music.GetVolume() * 0.66
                    music:Play()
                end
            end
            local nextBeat = Intro.Beats[beatIndex + 1]
            if nextBeat and elapsed >= nextBeat.At then
                repeat
                    beatIndex += 1
                    nextBeat = Intro.Beats[beatIndex + 1]
                until not nextBeat or elapsed < nextBeat.At
                line.MaxVisibleGraphemes = 0
                line.Text = Intro.Beats[beatIndex].Text
                line.TextColor3 = if beatIndex == #Intro.Beats then gold else Color3.new(1, 1, 1)
                graphemeCount = 0
                for _ in utf8.graphemes(line.Text) do
                    graphemeCount += 1
                end
            end
            local beat = Intro.Beats[beatIndex]
            if beat then
                local count = math.min(graphemeCount, math.floor((elapsed - beat.At) * Intro.GraphemesPerSecond) + 1)
                line.MaxVisibleGraphemes = count
                setTyping(count < graphemeCount)
            else
                setTyping(false)
            end
        end)
    end

    local function observe(character: Model)
        if stop then
            stop()
        end
        if attributeConnection then
            attributeConnection:Disconnect()
        end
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
        tryStart(character)
    end
    player.CharacterAdded:Connect(observe)
    player.CharacterRemoving:Connect(function(character)
        if activeCharacter == character then
            activeCharacter = nil
            if attributeConnection then
                attributeConnection:Disconnect()
                attributeConnection = nil
            end
            if stop then
                stop()
            end
        end
    end)
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
        if activeCharacter then
            tryStart(activeCharacter)
        end
    end)
    if player.Character then
        observe(player.Character)
    end
end

return Controller
