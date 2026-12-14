--!strict
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Intro = require(game:GetService("ReplicatedStorage").Shared.Constants.PreTutorialIntro)

local Controller = {}
local RENDER_STEP = "PreTutorialIntro"

local function buildPlaceholder(playerGui: PlayerGui): (ScreenGui, ImageLabel)
    local layer = Instance.new("ScreenGui")
    layer.Name, layer.DisplayOrder, layer.ResetOnSpawn = "PreTutorialIntro", 75, false
    layer.IgnoreGuiInset = true

    local card = Instance.new("ImageLabel")
    card.Name, card.Size = "OpeningPlaceholder", UDim2.fromScale(1, 1)
    card.BackgroundColor3, card.BorderSizePixel = Color3.new(0, 0, 0), 0
    card.Image, card.ScaleType = Intro.OpeningImageId, Enum.ScaleType.Fit
    card.Active = true
    card.Parent = layer
    layer.Parent = playerGui
    return layer, card
end

function Controller.Init()
    local player = Players.LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
    if Intro.OpeningImageId ~= "" then
        task.spawn(function()
            pcall(function()
                ContentProvider:PreloadAsync({ Intro.OpeningImageId })
            end)
        end)
    end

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

        local layer, card = buildPlaceholder(playerGui)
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
            card.Visible = elapsed < Intro.DropAt
        end

        stop = function()
            RunService:UnbindFromRenderStep(RENDER_STEP)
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
