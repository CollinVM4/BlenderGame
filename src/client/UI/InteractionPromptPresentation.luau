--!strict
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Style = require(script.Parent.WorldBillboardStyle)
local TextStyle = require(game:GetService("ReplicatedStorage").Shared.Constants.DialogueTextStyle)
local TouchTargets = require(script.Parent.MobilePromptTouchTargets)
local Debug = require(game:GetService("ReplicatedStorage").Shared.MobilePromptDebug)
local Presentation = {}
-- Largest existing order bubble radius (45 * 1.25). Customer actions and the
-- dispenser use this budget; native PromptShown/Hidden still owns eligibility.
local CUSTOMER_ORDER_DISTANCE = 56.25

export type Settings = {
    ActionText: string?,
    FormatText: ((string, boolean) -> string)?,
    KeyText: string?,
    MaxDistance: number?,
    PixelSize: Vector2?,
    WidthStuds: number?,
    HeightStuds: number?,
    TextSize: number?,
    InputOnly: boolean?,
    CustomerAction: string?,
    TouchWidth: number?,
    TouchHeight: number?,
    TouchCenterY: number?, -- Fraction of the visual canvas height.
    CanvasWidth: number?, -- Reference canvas used to align the separate touch target.
    CanvasHeight: number?,
    Available: (() -> boolean)?,
}

-- One visible view; the caller owns PromptShown/PromptHidden and calls cleanup.
function Presentation.Create(
    prompt: ProximityPrompt,
    origin: Attachment | BasePart | Model,
    parent: Instance,
    inputType: Enum.ProximityPromptInputType,
    settings: Settings?
): (() -> (), BillboardGui)
    local config: Settings = settings or {}
    local paddedTouch = inputType == Enum.ProximityPromptInputType.Touch and config.TouchWidth ~= nil
    local stashPrompt = prompt:GetAttribute("PlayerStashPrompt") == true
    local gui = Instance.new("BillboardGui")
    gui.Name = "InteractionPromptDisplay"
    gui.Adornee = origin
    local customer = config.CustomerAction ~= nil and not stashPrompt
    local pixelSize = if customer then nil else config.PixelSize
    -- Preserve the existing overlay so an available interaction stays readable.
    Style.ApplyBillboard(gui, {
        PixelSize = pixelSize,
        WidthStuds = if pixelSize then nil elseif customer then 7.1 else config.WidthStuds or 8.4,
        HeightStuds = if pixelSize then nil elseif customer then 1.45 else config.HeightStuds or 1.7,
        MaxDistance = config.MaxDistance or (if stashPrompt then 30 else 25),
    })
    -- Inactive GuiBase3d disables its whole subtree. Touch input gets its own
    -- small active billboard; the decorative quad must never sink throw taps.
    gui.Active = not paddedTouch

    -- A transparent button preserves touch/click input through the prompt's API.
    local inputButton = if paddedTouch then nil else Instance.new("TextButton")
    local text = (inputButton or Instance.new("TextLabel")) :: TextLabel
    text.Name = "Action"
    if paddedTouch then
        text.Active = false
    end
    Style.ApplyText(text, { TextSize = config.TextSize, TextScaled = pixelSize == nil })
    if origin.Name == "DispenserTextOrigin" or stashPrompt or prompt:GetAttribute("JackedNoobPrompt") == true then
        TextStyle.Apply(text, config.TextSize or 24, gui)
    end
    if config.CustomerAction and not stashPrompt then
        -- Shared input behavior, with a compact customer-only visual treatment.
        local billboard = gui :: BillboardGui
        billboard.StudsOffset = Vector3.zero
        billboard.SizeOffset = Vector2.new(0, -(22 + 12) / 44) -- Top edge 12px below the shared rig anchor.
        if config.CustomerAction == "Serve" and origin:IsA("Attachment") then
            local root = origin.Parent
            if root and root:IsA("BasePart") then
                -- Center at the waist, scaled with the rig, without moving the shared anchor.
                billboard.StudsOffsetWorldSpace = Vector3.new(0, root.Size.Y * 0.25 - origin.Position.Y, 0)
                billboard.SizeOffset = Vector2.new(0, 0)
            end
        end
        text.Font = TextStyle.Font
        text.TextSize = 21
        text.TextColor3 = if config.CustomerAction == "TakeOrder" then TextStyle.Gold else Color3.fromRGB(120, 235, 255)
        TextStyle.Outline(text, gui)
    end
    if inputButton then
        inputButton.AutoButtonColor = false
    end
    text.TextScaled = pixelSize == nil
    text.Parent = gui
    gui.Parent = parent

    local connections: { RBXScriptConnection } = {}
    if customer or (origin.Name == "DispenserTextOrigin" and not stashPrompt) then
        local player = Players.LocalPlayer
        local function refreshDrawDistance()
            -- Camera zoom is measured from its character focus, whereas billboard
            -- culling is measured from the camera. The existing order radius
            -- covers the nearby customer/rig offset without widening activation.
            gui.MaxDistance = math.max(config.MaxDistance or 0, player.CameraMaxZoomDistance + CUSTOMER_ORDER_DISTANCE)
        end
        table.insert(connections, player:GetPropertyChangedSignal("CameraMaxZoomDistance"):Connect(refreshDrawDistance))
        refreshDrawDistance()
    end
    local track: Frame? = nil
    local fill: Frame? = nil
    local fillTween: Tween? = nil
    if prompt.Name == "DispensePrompt" and (prompt.HoldDuration or 0) > 0 then
        text.Size = UDim2.fromScale(1, 0.76)
        local bar = Instance.new("Frame")
        bar.Name = "HoldProgress"
        bar.AnchorPoint = Vector2.new(0.5, 1)
        bar.Position = UDim2.fromScale(0.5, 0.98)
        bar.Size = UDim2.fromScale(0.64, 0.19)
        bar.BackgroundColor3 = TextStyle.Dark
        bar.BackgroundTransparency = 0.3
        bar.BorderSizePixel = 0
        bar.Parent = gui
        local outline = Instance.new("UIStroke")
        outline.Color = TextStyle.White
        outline.Transparency = 0.55
        outline.Parent = bar
        local progress = Instance.new("Frame")
        progress.Name = "Fill"
        progress.BackgroundColor3 = TextStyle.Gold
        progress.BorderSizePixel = 0
        progress.Size = UDim2.fromScale(0, 1)
        progress.Parent = bar
        local foam = Instance.new("Frame")
        foam.Name = "Foam"
        foam.BackgroundColor3 = TextStyle.White
        foam.BackgroundTransparency = 0.22
        foam.BorderSizePixel = 0
        foam.Size = UDim2.fromScale(1, 0.22)
        foam.Parent = progress
        track, fill = bar, progress
    end
    local holding = false
    local triggered = false
    local function refresh()
        local key = config.KeyText
        if not key then
            if inputType == Enum.ProximityPromptInputType.Touch then
                key = "TAP"
            elseif inputType == Enum.ProximityPromptInputType.Gamepad then
                key = prompt.GamepadKeyCode.Name
            else
                key = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
                if key == "" then
                    key = prompt.KeyboardKeyCode.Name
                end
            end
        end
        text.Text = string.format(
            "[%s] %s%s",
            key or "",
            if holding then "HOLD " else "",
            config.ActionText or prompt.ActionText
        )
        if fill then
            text.Text = if triggered
                then "POURING!"
                elseif holding then "FILLING CUP..."
                elseif inputType == Enum.ProximityPromptInputType.Touch then "HOLD TO POUR"
                else string.format("HOLD [%s] TO POUR", key or "")
            text.TextColor3 = if holding or triggered then TextStyle.Gold else TextStyle.White
            text.TextTransparency = 0
        end
        if config.FormatText then
            text.Text = config.FormatText(key or "", holding)
        end
        if config.InputOnly then
            text.Text = string.format("%s[%s]", if holding then "HOLD " else "", key or "")
        end
    end
    for _, property in { "ActionText", "KeyboardKeyCode", "GamepadKeyCode" } do
        table.insert(connections, prompt:GetPropertyChangedSignal(property):Connect(refresh))
    end
    local function startHold()
        if holding then
            return
        end
        holding, triggered = true, false
        if fill and track then
            track.BackgroundTransparency = 0.05
            fill.Size = UDim2.fromScale(0.06, 1)
            fill.BackgroundColor3 = Color3.fromRGB(255, 155, 81)
            local tween = TweenService:Create(fill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), {
                Size = UDim2.fromScale(1, 1),
                BackgroundColor3 = TextStyle.Gold,
            })
            fillTween = tween
            tween:Play()
        end
        refresh()
    end
    local function stopHold()
        holding, triggered = false, false
        if fillTween then
            fillTween:Cancel()
            fillTween = nil
        end
        if fill and track then
            fill.Size = UDim2.fromScale(0, 1)
            track.BackgroundTransparency = 0.3
        end
        refresh()
    end
    table.insert(connections, prompt.PromptButtonHoldBegan:Connect(startHold))
    table.insert(connections, prompt.PromptButtonHoldEnded:Connect(stopHold))
    if fill then
        table.insert(
            connections,
            prompt.Triggered:Connect(function()
                if not holding then
                    return
                end
                triggered = true
                if fillTween then
                    fillTween:Cancel()
                    fillTween = nil
                end
                if fill then
                    fill.Size = UDim2.fromScale(1, 1)
                    fill.BackgroundColor3 = TextStyle.Green
                end
                refresh()
            end)
        )
    end
    local activeInput: InputObject? = nil
    local alive = true
    local function release()
        if activeInput then
            activeInput = nil
            if paddedTouch then
                text.TextTransparency = 0
            end
            if fill then
                stopHold()
            end
            if prompt.Parent then
                prompt:InputHoldEnd()
            end
        end
    end
    local function begin(input: InputObject)
        local reason: string? = nil
        if not alive then
            reason = "hidden view"
        elseif activeInput then
            reason = "prompt already held by another finger"
        elseif not prompt.Enabled then
            reason = "disabled prompt"
        elseif not prompt:IsDescendantOf(workspace) then
            reason = "invalid source: prompt outside Workspace"
        elseif config.Available and not config.Available() then
            reason = "invalid source: ingredient registration, identity or ownership changed"
        end
        if reason then
            if paddedTouch then
                Debug.Log(prompt, "REJECTED", reason)
            end
            return
        end
        activeInput = input
        -- Immediate, display-only feedback. Inventory still waits for the server.
        if fill then
            startHold()
        elseif paddedTouch then
            text.TextTransparency = 0.25
        end
        if paddedTouch then
            Debug.Log(prompt, "HOLD BEGIN", "client HoldDuration=" .. tostring(prompt.HoldDuration))
        end
        prompt:InputHoldBegin()
    end
    local unregister: (() -> ())? = nil
    local inputGui: BillboardGui? = nil
    if paddedTouch then
        local touchGui = Instance.new("BillboardGui")
        inputGui = touchGui
        touchGui.Name = "InteractionPromptTouchInput"
        touchGui.Active = true
        local widthRatio = assert(config.TouchWidth) / (config.CanvasWidth or 300)
        local heightRatio = (config.TouchHeight or 96) / (config.CanvasHeight or 56)
        local function alignInput()
            Style.ApplyBillboard(touchGui, {
                PixelSize = if pixelSize
                    then Vector2.new(gui.Size.X.Offset * widthRatio, gui.Size.Y.Offset * heightRatio)
                    else nil,
                WidthStuds = if pixelSize then nil else gui.Size.X.Scale * widthRatio,
                HeightStuds = if pixelSize then nil else gui.Size.Y.Scale * heightRatio,
                MaxDistance = gui.MaxDistance,
                AlwaysOnTop = gui.AlwaysOnTop,
                ResetOnSpawn = gui.ResetOnSpawn,
            })
            touchGui.Adornee = gui.Adornee
            touchGui.StudsOffset = gui.StudsOffset
            touchGui.StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace
            -- SizeOffset is measured in each billboard's own dimensions. Positive
            -- Y moves upward; the row's fraction is measured downward from top.
            touchGui.SizeOffset = Vector2.new(
                gui.SizeOffset.X / widthRatio,
                (gui.SizeOffset.Y + 0.5 - (config.TouchCenterY or 0.5)) / heightRatio
            )
            touchGui.Enabled = gui.Enabled
            touchGui.Parent = gui.Parent
        end
        for _, property in
            {
                "Size",
                "Adornee",
                "StudsOffset",
                "StudsOffsetWorldSpace",
                "SizeOffset",
                "MaxDistance",
                "AlwaysOnTop",
                "ResetOnSpawn",
                "Enabled",
                "Parent",
            }
        do
            table.insert(connections, gui:GetPropertyChangedSignal(property):Connect(alignInput))
        end
        alignInput()
        local target = Instance.new("TextButton")
        target.Name = "TouchTarget"
        target.Text = ""
        target.BackgroundTransparency = 1
        target.AutoButtonColor = false
        target.Active = true
        target.Selectable = false
        target.ZIndex = text.ZIndex + 1
        target.AnchorPoint = Vector2.new(0.5, 0.5)
        target.Position = UDim2.fromScale(0.5, 0.5)
        target.Size = UDim2.fromScale(1, 1)
        target.Parent = touchGui
        unregister = TouchTargets.Register(prompt, touchGui, target, begin, config.Available)
    else
        table.insert(
            connections,
            text.InputBegan:Connect(function(input)
                local touch = input.UserInputType == Enum.UserInputType.Touch
                local click = input.UserInputType == Enum.UserInputType.MouseButton1 and prompt.ClickablePrompt
                if touch or click then
                    begin(input)
                end
            end)
        )
    end
    table.insert(
        connections,
        UserInputService.InputEnded:Connect(function(input)
            if input == activeInput then
                release()
            end
        end)
    )
    if paddedTouch then
        table.insert(
            connections,
            UserInputService.InputChanged:Connect(function(input)
                if input == activeInput and input.UserInputState == Enum.UserInputState.Cancel then
                    release()
                end
            end)
        )
        table.insert(
            connections,
            prompt.Triggered:Connect(function()
                Debug.Log(prompt, "TRIGGERED", "client native event; server dispatch is logged separately")
            end)
        )
    end
    table.insert(
        connections,
        UserInputService.WindowFocusReleased:Connect(function()
            release()
            if fill and (holding or triggered) then
                stopHold()
            end
        end)
    )
    refresh()
    return function()
        alive = false
        if fillTween then
            fillTween:Cancel()
        end
        if unregister then
            unregister()
        end
        for _, connection in connections do
            connection:Disconnect()
        end
        release()
        if inputGui then
            inputGui:Destroy()
        end
        gui:Destroy()
    end,
        gui
end

return Presentation
