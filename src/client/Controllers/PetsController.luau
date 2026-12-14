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
local ink = Color3.fromRGB(18, 32, 65)
local blue = Color3.fromRGB(28, 143, 248)
local gold = Color3.fromRGB(255, 197, 55)
local white = Color3.new(1, 1, 1)
local function box(obj: GuiObject, parent: Instance, x: number, y: number, w: number, h: number, color: Color3?)
    obj.Position = UDim2.fromOffset(x, y)
    obj.Size = UDim2.fromOffset(w, h)
    obj.BorderSizePixel = 0
    if color then
        obj.BackgroundColor3 = color
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 14)
        corner.Parent = obj
        local outline = Instance.new("UIStroke")
        outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        outline.Color = ink
        outline.Thickness = 3
        outline.Parent = obj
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
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 2
    stroke.Color = ink
    stroke.Parent = l
    return l
end
local function button(parent: Instance, name: string, x: number, y: number, w: number, h: number, c: Color3)
    local b = Instance.new("TextButton")
    box(b, parent, x, y, w, h, c)
    b.Text = ""
    b.Name = name
    return b
end

function Controller.Init()
    local player = Players.LocalPlayer
    local gui = player:WaitForChild("PlayerGui")
    local remote = Storage:WaitForChild("ManagePet") :: RemoteFunction
    Muncher.Start()
    local screen = Instance.new("ScreenGui")
    screen.Name = "PetMenu"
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
    label(paw, "PETS", 0, 35, 78, 24, 22)
    local hint = label(screen, "", 0, 0, 176, 42, 19, gold)
    hint.Position = UDim2.fromScale(0.18, 0.71)
    hint.AnchorPoint = Vector2.new(0, 0.5)
    local dim = button(screen, "Dismiss", 0, 0, 0, 0, ink)
    dim.Size = UDim2.fromScale(1, 1)
    dim.BackgroundTransparency = 0.36
    dim.Selectable = false
    local panel = Instance.new("Frame")
    box(panel, screen, 0, 0, 498, 374, Color3.fromRGB(40, 82, 147))
    panel.Active = true
    panel.AnchorPoint = Vector2.new(0.5, 0.5)
    panel.Position = UDim2.fromScale(0.5, 0.5)
    local scale = Instance.new("UIScale")
    scale.Parent = panel
    local function resize()
        scale.Scale = math.min(1.3, (screen.AbsoluteSize.X - 24) / 498, (screen.AbsoluteSize.Y - 20) / 374)
        pawScale.Scale = math.clamp(screen.AbsoluteSize.Y / 720, 0.76, 1.32)
    end
    screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
    resize()
    label(panel, "PETS", 16, 5, 99, 48, 37, gold)
    local cash = label(panel, "", 124, 9, 302, 40, 21)
    local close = button(panel, "Close", 440, 8, 46, 43, Color3.fromRGB(253, 81, 89))
    label(close, "X", 0, 0, 46, 43, 26)
    local preview = Instance.new("ViewportFrame")
    box(preview, panel, 16, 62, 165, 153, blue)
    local camera = Instance.new("Camera")
    camera.FieldOfView = 34
    camera.CFrame = CFrame.lookAt(Vector3.new(2, 1, -5.3), Vector3.zero)
    camera.Parent = preview
    preview.CurrentCamera = camera
    preview.Ambient = Color3.fromRGB(213, 211, 221)
    Muncher.Create().Parent = preview
    label(panel, "Storage Muncher", 190, 62, 292, 40, 29)
    local tierLabel = label(panel, "", 191, 104, 290, 31, 22, gold)
    local current = label(panel, "", 190, 138, 292, 32, 19)
    local progress = {}
    for i = 1, 4 do
        local tile = Instance.new("Frame")
        box(tile, panel, 193 + (i - 1) * 74, 178, 64, 37, ink)
        label(tile, tostring(i), 0, 0, 64, 37, 21)
        progress[i] = tile
    end
    local nextLine = label(panel, "", 14, 220, 470, 40, 22, gold)
    local buy = button(panel, "Buy", 16, 266, 287, 57, Color3.fromRGB(40, 194, 111))
    local price = label(buy, "", 6, 4, 275, 49, 24)
    local other = button(panel, "EquipOrPass", 314, 266, 168, 57, blue)
    local action = label(other, "", 3, 4, 162, 49, 22)
    local status = label(panel, "", 12, 329, 474, 35, 18)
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
        tierLabel.Text = if row
            then "Tier " .. tier .. (if active then "  •  Equipped" else "  •  Resting")
            else "Carry more on every trip"
        current.Text = if row then row.Description else "Follows you and holds extra items"
        for i, tile in progress do
            tile.BackgroundColor3 = if i <= tier then gold else ink
        end
        nextLine.Text = if upcoming
            then "Tier " .. (tier + 1) .. "   /   " .. upcoming.Description
            else "Max tier reached"
        price.Text = if not ready
            then "Unavailable"
            elseif not upcoming then "MAX"
            else (if row then "Upgrade   " else "Adopt   ") .. Money.Full(upcoming.Cost)
        buy.Active = ready and upcoming ~= nil and not pending
        buy.Selectable = buy.Active
        buy.BackgroundColor3 = if buy.Active and balance >= upcoming.Cost
            then Color3.fromRGB(40, 194, 111)
            else Color3.fromRGB(91, 117, 157)
        other.Visible = tier > 0 or (ready and passPrice ~= nil and attr("PetPassChecked") == true)
        action.Text = if tier > 0 then (if active then "Rest" else "Equip") else "R$ " .. tostring(passPrice)
        status.Text = if attr("PetLoadFailed")
            then "Couldn’t load pets. Rejoin to retry."
            elseif attr("PetSaveFailed") then "Save failed. Your tier may not carry over."
            elseif not ready then "Loading pets..."
            elseif pending then "Working..."
            elseif feedback ~= "" then feedback
            elseif not attr("PlotSessionId") then "Claim a plot to spend cash"
            elseif upcoming and balance < upcoming.Cost then "Earn "
                .. Money.Full(upcoming.Cost - balance)
                .. " more for this tier"
            else "Your pet is personal. Cash is shared."
        hint.Visible = ready
            and not seen
            and not panel.Visible
            and tier == 0
            and attr("TutorialStage") == "Complete"
            and (tonumber(attr("PetServes")) or 0) >= 3
            and (tonumber(attr("PetServes")) or 0) < 5
        hint.Text = if balance >= Pets.Tiers[1].Cost then "Adopt a helper!" else "Meet your first pet!"
    end
    local handle = Panels.Register("Pets", {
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
            panel.Visible = false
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
            and (obj.Name == "PetsButton" or obj:GetAttribute("BlenderUI") == "Toggle:Pets")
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
            return remote:InvokeServer(
                command,
                tonumber(attr("PetTier")),
                { PlotSessionId = attr("PlotSessionId"), MembershipRevision = attr("PlotMembershipRevision") }
            )
        end)
        pending = false
        feedback = if ok then result else "Try again"
        refresh()
        task.delay(3, function()
            feedback = ""
            refresh()
        end)
    end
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
            request(if (tonumber(attr("PetSlots")) or 0) > 0 then "Rest" else "Equip")
        elseif passPrice then
            Market:PromptGamePassPurchase(player, Pets.PassId)
        end
    end)
    for _, key in
        {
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
