--!strict
local Players = game:GetService("Players")
local Social = game:GetService("SocialService")
local Input = game:GetService("UserInputService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Style = require(Shared.Constants.DialogueTextStyle)
local Notifications = require(script.Parent.Parent.UI.MenuNotifications)
local Registry = require(script.Parent.Parent.UI.UIRegistry)
local player = Players.LocalPlayer
local Controller = {}
local offered = false

local function show(plot: Instance, session: string, data: string)
    if offered or not plot then
        return
    end
    offered = true
    local character = player.Character
    local function eligible(): boolean
        return player.Character == character
            and character ~= nil
            and player:GetAttribute("PlotSessionId") == session
            and plot:IsDescendantOf(workspace)
            and plot:GetAttribute("PlotSessionId") == session
            and plot:GetAttribute("OwnerUserId") == player.UserId
            and not plot:GetAttribute("TeammateUserId")
            and plot:GetAttribute("JoinMode") ~= "Closed"
    end

    task.wait(3) -- Let the first sale and cash animation finish.
    if not eligible() then
        return
    end
    local ok, allowed = pcall(function()
        return Social:CanSendGameInviteAsync(player)
    end)
    if not ok or not allowed or not eligible() then
        return
    end

    local playerGui = player:FindFirstChildOfClass("PlayerGui")
    if not playerGui then
        return
    end
    local gui = Instance.new("ScreenGui")
    gui.Name = "StandInvite"
    gui.Enabled = true
    gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
    local card = Instance.new("Frame")
    local touch = Input.PreferredInput == Enum.PreferredInput.Touch
    card.AnchorPoint = Vector2.new(0.5, if touch then 0 else 1)
    card.Position = if touch then UDim2.new(0.5, 0, 0, 12) else UDim2.fromScale(0.5, 0.8)
    card.Size = UDim2.new(1, -24, 0, 150)
    card.BackgroundColor3 = Color3.fromRGB(25, 101, 192)
    card.BorderSizePixel = 0
    Instance.new("UISizeConstraint", card).MaxSize = Vector2.new(364, 150)
    Instance.new("UICorner", card).CornerRadius = UDim.new(0, 16)
    local border = Instance.new("UIStroke", card)
    border.Color, border.Thickness = Style.Dark, 3
    card.Parent = gui

    local function line(copy: string, y: number, size: number, color: Color3)
        local label = Instance.new("TextLabel")
        Style.Apply(label, size)
        label.Text, label.TextColor3 = copy, color
        label.BackgroundTransparency = 1
        label.Position = UDim2.fromOffset(10, y)
        label.Size = UDim2.new(1, -20, 0, size + 4)
        label.TextScaled = true
        Instance.new("UITextSizeConstraint", label).MaxTextSize = size
        label.Parent = card
    end
    line("Better with a friend!", 6, 26, Style.White)
    line("When a new friend joins, earn", 38, 17, Style.White)
    line("$20,000 for your stand", 60, 22, Style.Gold)

    local function button(copy: string, x: number, color: Color3): TextButton
        local action = Instance.new("TextButton")
        Style.Apply(action, 17)
        action.Text, action.BackgroundColor3 = copy, color
        action.Position = UDim2.new(x, if x == 0 then 12 else 4, 1, -56)
        action.Size = UDim2.new(0.5, -16, 0, 44)
        action.TextScaled = true
        Instance.new("UITextSizeConstraint", action).MaxTextSize = 17
        Instance.new("UICorner", action).CornerRadius = UDim.new(0, 10)
        action.Selectable = true
        action.Parent = card
        return action
    end
    local invite = button("Invite a Friend", 0, Color3.fromRGB(36, 189, 89))
    local later = button("Maybe Later", 0.5, Color3.fromRGB(19, 65, 126))
    invite.NextSelectionRight, later.NextSelectionLeft = later, invite

    local connections: { RBXScriptConnection } = {}
    local remaining = 12
    local shownAt: number? = nil
    local revision = 0
    -- ScreenGuis stack by DisplayOrder. Keep the card mounted even when covered.
    local function updateLayer()
        local covered = Notifications.IsOpen("Upgrades")
        if not covered and shownAt then
            return
        end
        revision += 1
        invite.Interactable, later.Interactable = not covered, not covered
        invite.Selectable, later.Selectable = not covered, not covered
        if covered then
            local order = -1
            for _, desktop in Registry.Desktops(playerGui) do
                local root = Registry.ActiveRoot(desktop, playerGui)
                if root then
                    order = math.min(order, root.DisplayOrder - 1)
                end
            end
            gui.DisplayOrder = order
            if shownAt then
                remaining -= os.clock() - shownAt
                shownAt = nil
            end
            return
        end

        gui.DisplayOrder = 16
        if not eligible() or remaining <= 0 then
            gui:Destroy()
            return
        end
        local token = revision
        shownAt = os.clock()
        task.delay(remaining, function()
            if revision == token and gui.Parent then
                gui:Destroy()
            end
        end)
    end
    local stopWatching = Notifications.OnChanged("Upgrades", updateLayer)
    gui.Destroying:Connect(function()
        stopWatching()
        for _, connection in connections do
            connection:Disconnect()
        end
    end)
    local function dismiss()
        if gui.Parent then
            gui:Destroy()
        end
    end
    local function refresh()
        if not eligible() then
            dismiss()
        end
    end
    for _, name in { "PlotSessionId", "OwnerUserId", "TeammateUserId", "JoinMode" } do
        table.insert(connections, plot:GetAttributeChangedSignal(name):Connect(refresh))
    end
    table.insert(connections, player:GetAttributeChangedSignal("PlotSessionId"):Connect(refresh))
    table.insert(connections, player.CharacterRemoving:Connect(dismiss))
    later.Activated:Connect(function()
        if later.Interactable then
            dismiss()
        end
    end)
    invite.Activated:Connect(function()
        if not invite.Interactable then
            return
        end
        if not gui.Parent or not eligible() then
            dismiss()
            return
        end
        dismiss()
        local options = Instance.new("ExperienceInviteOptions")
        options.LaunchData = data
        pcall(function()
            Social:PromptGameInvite(player, options)
        end)
        options:Destroy()
    end)
    gui.Parent = playerGui
    updateLayer()
end

function Controller.Init()
    local event = Shared.Events:WaitForChild("StandInvite") :: RemoteEvent
    event.OnClientEvent:Connect(show)
end

return Controller
