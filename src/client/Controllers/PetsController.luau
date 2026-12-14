--!strict
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Market = game:GetService("MarketplaceService")
local GuiService = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local Panels = require(script.Parent.Parent.UI.PanelManager)
local Pets = require(Storage.Shared.Constants.Pets)
local Money = require(Storage.Shared.MoneyFormat)
local Muncher = require(script.Parent.StorageMuncher)
local Controller = {}
local ink = Color3.fromRGB(24, 39, 65)
local blue = Color3.fromRGB(26, 106, 224)
local white = Color3.new(1, 1, 1)
local muted = Color3.fromRGB(79, 98, 125)
local pale = Color3.fromRGB(229, 238, 250)
local gold = Color3.fromRGB(255, 207, 78)
local function box(obj: GuiObject, parent: Instance, x: number, y: number, w: number, h: number, color: Color3?)
    obj.Position = UDim2.fromOffset(x, y)
    obj.Size = UDim2.fromOffset(w, h)
    obj.BorderSizePixel = 0
    if color then
        obj.BackgroundColor3 = color
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 14)
        corner.Parent = obj
    else
        obj.BackgroundTransparency = 1
    end
    obj.Parent = parent
end
local function label(
    parent: Instance,
    value: string,
    x: number,
    y: number,
    w: number,
    h: number,
    size: number,
    color: Color3?
)
    local l = Instance.new("TextLabel")
    box(l, parent, x, y, w, h, nil)
    l.Font = Enum.Font.FredokaOne
    l.Text = value
    l.TextColor3 = color or white
    l.TextScaled = true
    local limit = Instance.new("UITextSizeConstraint")
    limit.MaxTextSize = size
    limit.Parent = l
    if color == ink or color == muted or color == blue then
        l.Font = if size >= 25 then Enum.Font.FredokaOne else Enum.Font.GothamMedium
    elseif parent:IsA("ScreenGui") then
        local stroke = Instance.new("UIStroke")
        stroke.Thickness = 2
        stroke.Color = ink
        stroke.Parent = l
    end
    return l
end
local function button(parent: Instance, name: string, x: number, y: number, w: number, h: number, c: Color3)
    local b = Instance.new("TextButton")
    box(b, parent, x, y, w, h, c)
    b.Text = ""
    b.Name = name
    return b
end

-- Orbit the preview camera only. The active pointer keeps ownership outside the frame.
local function previewControls(frame: ViewportFrame)
    local camera = Instance.new("Camera")
    camera.FieldOfView = 36
    camera.Parent = frame
    frame.CurrentCamera = camera
    frame.Ambient = Color3.fromRGB(136, 153, 184)
    frame.LightColor = Color3.fromRGB(255, 249, 232)
    frame.LightDirection = Vector3.new(0.6, -0.8, -0.55)
    frame.Active = true
    Muncher.Create().Parent = frame
    local marker = Instance.new("Frame")
    marker.Name = "Heading"
    marker.AnchorPoint = Vector2.new(0.5, 0.5)
    box(marker, frame.Parent :: Instance, 0, 0, 9, 9, blue)
    local yaw, pitch = 0, 0.15
    local function orbit(dx: number, dy: number)
        yaw += dx
        pitch = math.clamp(pitch + dy, -0.65, 0.65)
        marker.Position = frame.Position + UDim2.fromOffset(112 + 91 * math.sin(yaw), 101 + 91 * math.cos(yaw))
        camera.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(-pitch, 0, 0) * CFrame.new(0, 0, 5.95)
    end
    orbit(0, 0)
    local pointer: InputObject? = nil
    local last = Vector3.zero
    frame.InputBegan:Connect(function(input)
        if
            not pointer
            and (
                input.UserInputType == Enum.UserInputType.Touch
                or input.UserInputType == Enum.UserInputType.MouseButton1
            )
        then
            pointer = input
            last = input.Position
        end
    end)
    Input.InputChanged:Connect(function(input)
        local active = pointer
        if
            not active
            or not (
                input == active
                or (
                    active.UserInputType == Enum.UserInputType.MouseButton1
                    and input.UserInputType == Enum.UserInputType.MouseMovement
                )
            )
        then
            return
        end
        local delta = input.Position - last
        last = input.Position
        orbit(-delta.X * math.pi / math.max(1, frame.AbsoluteSize.X), delta.Y * 2 / math.max(1, frame.AbsoluteSize.Y))
    end)
    Input.InputEnded:Connect(function(input)
        if input == pointer or input.UserInputType == Enum.UserInputType.MouseButton1 then
            pointer = nil
        end
    end)
    return orbit, function()
        pointer = nil
    end
end

function Controller.Init()
    local player = Players.LocalPlayer
    local gui = player:WaitForChild("PlayerGui")
    local remote = Storage:WaitForChild("ManagePet") :: RemoteFunction
    Muncher.Start()
    local screen = Instance.new("ScreenGui")
    screen.Name = "HelpersMenu"
    screen.ResetOnSpawn = false
    screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    screen.DisplayOrder = 15
    screen.Parent = gui
    local paw = button(screen, "Paw", 0, 0, 78, 58, blue)
    paw.AnchorPoint = Vector2.new(0.5, 0.5)
    paw.Position = UDim2.fromScale(0.09, 0.71)
    local pawScale = Instance.new("UIScale")
    pawScale.Parent = paw
    for _, spot in { { 19, 14, 9 }, { 29, 7, 9 }, { 41, 7, 9 }, { 51, 14, 9 }, { 26, 19, 26 } } do
        local dot = Instance.new("Frame")
        dot.BorderSizePixel = 0
        dot.BackgroundColor3 = white
        dot.Position = UDim2.fromOffset(spot[1], spot[2])
        dot.Size = UDim2.fromOffset(spot[3], math.min(18, spot[3] + 2))
        Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
        dot.Parent = paw
    end
    label(paw, "Helpers", 2, 35, 74, 22, 19)
    local hint = label(screen, "", 0, 0, 176, 42, 19, gold)
    hint.Position = UDim2.fromScale(0.18, 0.71)
    hint.AnchorPoint = Vector2.new(0, 0.5)
    local shortcuts = Instance.new("Frame")
    box(shortcuts, screen, 0, 0, 136, 102, nil)
    shortcuts.AnchorPoint = Vector2.new(0, 0.5)
    shortcuts.Position = UDim2.new(0.09, 55, 0.71, 0)
    local quickScale = Instance.new("UIScale")
    quickScale.Parent = shortcuts
    local passQuick = button(shortcuts, "Pass", 0, 0, 136, 48, blue)
    local takeQuick = button(shortcuts, "Take", 0, 54, 136, 48, ink)
    local passText = label(passQuick, "", 6, 4, 124, 40, 17)
    local takeText = label(takeQuick, "", 6, 4, 124, 40, 17)
    local dim = button(screen, "Dismiss", 0, 0, 0, 0, ink)
    dim.Size = UDim2.fromScale(1, 1)
    dim.BackgroundTransparency = 0.4
    dim.Selectable = false
    local panel = Instance.new("Frame")
    box(panel, screen, 0, 0, 594, 370, white)
    panel.Active = true
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    local scale = Instance.new("UIScale")
    scale.Parent = panel
    local function resize()
        scale.Scale =
            math.clamp(math.min((screen.AbsoluteSize.X - 20) / 594, (screen.AbsoluteSize.Y - 14) / 370), 0.1, 1.35)
        pawScale.Scale = math.clamp(screen.AbsoluteSize.Y / 720, 0.76, 1.32)
        quickScale.Scale = math.clamp(screen.AbsoluteSize.Y / 720, 0.86, 1.15)
    end
    screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
    local function text(value: string, x: number, y: number, w: number, h: number, size: number, color: Color3)
        local l = label(panel, value, x, y, w, h, size, color)
        l.TextXAlignment = Enum.TextXAlignment.Left
        return l
    end
    text("Helpers", 22, 10, 180, 42, 34, ink)
    local cash = text("", 246, 12, 276, 38, 17, muted)
    cash.TextXAlignment = Enum.TextXAlignment.Right
    local close = button(panel, "Close", 536, 8, 46, 46, pale)
    label(close, "×", 0, 0, 46, 46, 30, ink)
    local preview = Instance.new("ViewportFrame")
    box(preview, panel, 18, 64, 224, 202, pale)
    local orbit, stopDrag = previewControls(preview)
    local left = button(panel, "RotateLeft", 18, 272, 52, 48, pale)
    local right = button(panel, "RotateRight", 190, 272, 52, 48, pale)
    label(left, "‹", 0, 0, 52, 46, 31, ink)
    label(right, "›", 0, 0, 52, 46, 31, ink)
    left.Activated:Connect(function()
        orbit(-math.pi / 6, 0)
    end)
    right.Activated:Connect(function()
        orbit(math.pi / 6, 0)
    end)
    label(panel, "Drag to turn", 74, 272, 112, 48, 16, muted)
    local tierLabel = text("", 264, 63, 310, 25, 17, blue)
    text("Storage Muncher", 264, 89, 312, 40, 32, ink)
    local current = text("", 264, 133, 310, 26, 18, muted)
    local give = button(panel, "Pass", 264, 169, 150, 49, blue)
    local take = button(panel, "Take", 424, 169, 150, 49, pale)
    local giveLabel = label(give, "", 6, 5, 138, 39, 18)
    local takeLabel = label(take, "", 6, 5, 138, 39, 18, ink)
    local tip = text("Pass ingredients over, then take them back when you need them.", 264, 165, 308, 54, 17, muted)
    tip.TextWrapped = true
    local nextLine = text("", 264, 229, 312, 32, 17, ink)
    local buy = button(panel, "Buy", 264, 271, 185, 50, blue)
    local price = label(buy, "", 6, 3, 173, 44, 19)
    local other = button(panel, "EquipOrPass", 459, 271, 115, 50, pale)
    local action = label(other, "", 5, 3, 105, 44, 18, ink)
    local status = label(panel, "", 14, 328, 566, 32, 16, muted)
    local pending = false
    local feedback = ""
    local passPrice: number? = nil
    local seen = false
    local function attr(name: string)
        return player:GetAttribute(name)
    end
    local function refresh()
        local tier = tonumber(attr("PetTier")) or 0
        local active = (tonumber(attr("PetSlots")) or 0) > 0
        local row = Pets.Tiers[tier]
        local upcoming = Pets.Tiers[tier + 1]
        local balance = tonumber(attr("playerCash")) or 0
        local ready = attr("PetReady") == true
        cash.Text = "Shared cash   " .. Money.Full(balance)
        local count = tonumber(attr("HelperCount")) or 0
        local slots = tonumber(attr("PetSlots")) or 0
        local canGive = active and count < slots and attr("HelperPassId") ~= nil
        local canTake = active and count > 0 and (tonumber(attr("CarryCount")) or 0) < 3
        tierLabel.Text = if active
            then "Tier " .. tier .. "    /    " .. count .. " of " .. slots .. " stored"
            elseif row then "Tier " .. tier .. "    /    Unequipped"
            else "Storage helper"
        current.Text = if row then row.Description else "Carries up to 6 ingredients"
        give.Visible = active
        take.Visible = active
        tip.Visible = not active
        giveLabel.Text = "Pass " .. tostring(attr("HeldIngredientId") or "item"):gsub("_", " ")
        takeLabel.Text = "Take " .. tostring(attr("HelperTop") or "item"):gsub("_", " ")
        give.Active = canGive and not pending
        take.Active = canTake and not pending
        give.BackgroundColor3 = if give.Active then blue else muted
        takeLabel.TextColor3 = if take.Active then ink else muted
        shortcuts.Visible = not panel.Visible and active
        passQuick.Visible = canGive
        takeQuick.Visible = canTake
        passText.Text = giveLabel.Text
        takeText.Text = takeLabel.Text
        nextLine.Text = if upcoming
            then "Tier " .. (tier + 1) .. "   /   " .. upcoming.Description
            else "All upgrades unlocked"
        price.Text = if not ready
            then "Unavailable"
            elseif not upcoming then "MAX"
            else (if row then "Upgrade   " else "Adopt   ") .. Money.Full(upcoming.Cost)
        buy.Active = ready and upcoming ~= nil and not pending
        buy.Selectable = buy.Active
        buy.Visible = upcoming ~= nil
        buy.BackgroundColor3 = if buy.Active and balance >= upcoming.Cost then blue else muted
        other.Visible = tier > 0 or (ready and passPrice ~= nil and attr("PetPassChecked") == true)
        buy.Size = UDim2.fromOffset(if other.Visible then 185 else 310, 50)
        price.Size = UDim2.new(1, -12, 0, 44)
        other.Position = UDim2.fromOffset(if upcoming then 459 else 264, 271)
        other.Size = UDim2.fromOffset(if upcoming then 115 else 310, 50)
        action.Size = UDim2.new(1, -10, 0, 44)
        action.Text = if tier > 0 then (if active then "Unequip" else "Equip") else "R$ " .. tostring(passPrice)
        status.Text = if attr("PetLoadFailed")
            then "Couldn’t load helpers. Rejoin to retry."
            elseif attr("PetSaveFailed") then "Save failed. Your tier may not carry over."
            elseif not ready then "Loading helpers..."
            elseif pending then "Working..."
            elseif feedback ~= "" then feedback
            elseif not attr("PlotSessionId") then "Claim a plot to spend cash"
            elseif upcoming and balance < upcoming.Cost then "Earn "
                .. Money.Full(upcoming.Cost - balance)
                .. " more for this tier"
            else "Your helper is personal. Cash is shared."
        hint.Visible = ready
            and not seen
            and not panel.Visible
            and tier == 0
            and attr("TutorialStage") == "Complete"
            and (tonumber(attr("PetServes")) or 0) >= 3
            and (tonumber(attr("PetServes")) or 0) < 5
        hint.Text = if balance >= Pets.Tiers[1].Cost then "Adopt a helper!" else "Meet your first helper!"
    end
    local handle = Panels.Register("Helpers", {
        Open = function()
            seen = true
            panel.Visible = true
            dim.Visible = true
            feedback = ""
            refresh()
            if Input.GamepadEnabled then
                GuiService.SelectedObject = if buy.Active then buy else close
            end
        end,
        Close = function()
            stopDrag()
            panel.Visible = false
            refresh()
            dim.Visible = false
            if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(panel) then
                GuiService.SelectedObject = nil
            end
        end,
    })
    paw.Activated:Connect(function()
        handle.Toggle()
    end)
    close.Activated:Connect(function()
        handle.Close()
    end)
    dim.Activated:Connect(function()
        handle.Close()
    end)
    local imported: { [GuiButton]: RBXScriptConnection } = {}
    local function bind(obj: Instance)
        if
            obj:IsA("GuiButton")
            and (obj.Name == "HelpersButton" or obj:GetAttribute("BlenderUI") == "Toggle:Helpers" or obj.Name == "PetsButton" or obj:GetAttribute(
                "BlenderUI"
            ) == "Toggle:Pets")
            and not imported[obj]
        then
            imported[obj] = obj.Activated:Connect(function()
                handle.Toggle()
            end)
            paw.Visible = false
        end
    end
    gui.DescendantAdded:Connect(bind)
    gui.DescendantRemoving:Connect(function(obj)
        if obj:IsA("GuiButton") and imported[obj] then
            imported[obj]:Disconnect()
            imported[obj] = nil
            paw.Visible = next(imported) == nil
        end
    end)
    for _, obj in gui:GetDescendants() do
        bind(obj)
    end
    local function request(command: string)
        if pending then
            return
        end
        pending = true
        refresh()
        local ok, result = pcall(function()
            return remote:InvokeServer(command, tonumber(attr("PetTier")), {
                Count = attr("HelperCount"),
                ItemId = attr("HelperPassId"),
                PlotSessionId = attr("PlotSessionId"),
                MembershipRevision = attr("PlotMembershipRevision"),
            })
        end)
        pending = false
        feedback = if ok then result else "Try again"
        refresh()
        task.delay(3, function()
            feedback = ""
            refresh()
        end)
    end
    give.Activated:Connect(function()
        if give.Active then
            request("Pass")
        end
    end)
    take.Activated:Connect(function()
        if take.Active then
            request("Take")
        end
    end)
    passQuick.Activated:Connect(function()
        request("Pass")
    end)
    takeQuick.Activated:Connect(function()
        request("Take")
    end)
    buy.Activated:Connect(function()
        if buy.Active then
            request("Buy")
        end
    end)
    other.Activated:Connect(function()
        if pending then
            return
        end
        if (tonumber(attr("PetTier")) or 0) > 0 then
            request(if (tonumber(attr("PetSlots")) or 0) > 0 then "Unequip" else "Equip")
        elseif passPrice then
            Market:PromptGamePassPurchase(player, Pets.PassId)
        end
    end)
    for _, key in
        {
            "HelperPassId",
            "HeldIngredientId",
            "CarryCount",
            "HelperCount",
            "HelperTop",
            "PetReady",
            "PetTier",
            "PetSlots",
            "PetServes",
            "PetLoadFailed",
            "PetSaveFailed",
            "PetPassChecked",
            "TutorialStage",
            "playerCash",
            "PlotSessionId",
        }
    do
        player:GetAttributeChangedSignal(key):Connect(refresh)
    end
    refresh()
    if Pets.PassId > 0 then
        local ok, info = pcall(function()
            return Market:GetProductInfoAsync(Pets.PassId, Enum.InfoType.GamePass)
        end)
        if ok and info.IsForSale then
            passPrice = info.PriceInRobux
            refresh()
        end
    end
end
return Controller
