--!strict
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Market = game:GetService("MarketplaceService")
local Input = game:GetService("UserInputService")
local HelperButton = require(script.Parent.Parent.UI.HelperButton)
local Panels = require(script.Parent.Parent.UI.PanelManager)
local Pets = require(Storage.Shared.Constants.Pets)
local Money = require(Storage.Shared.MoneyFormat)
local Muncher = require(script.Parent.StorageMuncher)
local Controller = {}
local Registry = require(script.Parent.Parent.UI.UIRegistry)
local started = false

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
    local model = Muncher.Create()
    model.Parent = frame
    local yaw, pitch = 0, 0.15
    local function orbit(dx: number, dy: number)
        yaw += dx
        pitch = math.clamp(pitch + dy, -0.65, 0.65)
        camera.CFrame = CFrame.Angles(0, yaw, 0) * CFrame.Angles(-pitch, 0, 0) * CFrame.new(0, 0, 5.95)
    end
    orbit(0, 0)
    local pointer: InputObject? = nil
    local last = Vector3.zero
    local begin = frame.InputBegan:Connect(function(input)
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
    local move = Input.InputChanged:Connect(function(input)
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
    local finish = Input.InputEnded:Connect(function(input)
        if input == pointer or input.UserInputType == Enum.UserInputType.MouseButton1 then
            pointer = nil
        end
    end)
    return function()
        begin:Disconnect()
        move:Disconnect()
        finish:Disconnect()
        camera:Destroy()
        model:Destroy()
    end
end

local function control(root: Instance, name: string): GuiButton?
    local obj = root:FindFirstChild(name, true) or root:FindFirstChild(name .. "_button_smooth", true)
    return if obj and obj:IsA("GuiButton") then obj else nil
end

local function label(root: Instance, name: string, text: string)
    local obj = root:FindFirstChild(name, true)
    if obj and obj:IsA("TextLabel") then
        obj.Text = text
    end
end

function Controller.Init()
    if started then
        return
    end
    started = true
    local player = Players.LocalPlayer
    local gui = player:WaitForChild("PlayerGui")
    local remote = Storage:WaitForChild("ManagePet") :: RemoteFunction
    Muncher.Start()
    local panel: GuiObject? = nil
    local card: GuiObject? = nil
    local pending = false
    local feedback = ""
    local seen = false
    local passPrice: number? = nil
    local handle = Panels.Register("Helpers", {
        Open = function()
            if panel then
                panel.Visible = true
            end
        end,
        Close = function()
            if panel then
                panel.Visible = false
            end
        end,
    })
    local badge: (boolean) -> () = function() end
    badge = HelperButton.Attach(gui, nil, function()
        seen = true
        badge(false)
        if panel then
            handle.Toggle()
        else
            Panels.Toggle("Upgrades")
        end
    end)
    local function attr(name: string)
        return player:GetAttribute(name)
    end
    local function refresh()
        local tier = tonumber(attr("PetTier")) or 0
        local count = tonumber(attr("HelperCount")) or 0
        local active = (tonumber(attr("PetSlots")) or 0) > 0
        local ready = attr("PetReady") == true
        local row = Pets.Tiers[tier]
        local nextRow = Pets.Tiers[tier + 1]
        badge(
            not seen
                and ready
                and tier == 0
                and attr("TutorialStage") == "Complete"
                and (tonumber(attr("PetServes")) or 0) >= 3
        )
        local root = panel or card
        if not root then
            return
        end
        if card then
            card.Visible = panel == nil
        end
        local buy = control(root, "Buy")
        local equip = control(root, "Equip")
        local robux = control(root, "Robux")
        local errorText = if attr("PetLoadFailed")
            then "Rejoin to load"
            elseif attr("PetSaveFailed") then "Save failed"
            else feedback
        label(root, "UpgradeTitle", "Storage Muncher")
        label(root, "CurrentValue", if row then row.Slots .. " slots" else "None")
        label(root, "NextValue", if nextRow then nextRow.Slots .. " slots" else "MAX")
        label(root, "Tier", "Tier " .. tier)
        label(root, "StorageCount", count .. "/" .. (if row then row.Slots else 0))
        label(root, "Description", if row then row.Description else "Carries extra ingredients automatically")
        label(root, "NextPerk", if nextRow then nextRow.Description else "Max tier")
        label(root, "PurchasePrice", if nextRow then Money.Full(nextRow.Cost) else "")
        label(root, "Status", errorText)
        label(
            root,
            "BuyLabel",
            if pending
                then "..."
                elseif errorText ~= "" and not root:FindFirstChild("Status", true) then errorText
                elseif not ready then "..."
                elseif not nextRow then "MAX"
                elseif tier == 0 then "BUY"
                else "UPGRADE"
        )
        label(root, "EquipLabel", if active then "Unequip" else "Equip")
        if buy then
            buy.Interactable = ready and not pending and nextRow ~= nil
        end
        if equip then
            equip.Visible = tier > 0
            equip.Interactable = not pending and count == 0
        end
        if robux then
            robux.Visible = tier == 0 and ready and passPrice ~= nil and attr("PetPassChecked") == true
            label(root, "RobuxPrice", "R$ " .. tostring(passPrice or 0))
        end
    end
    local function request(action: string)
        if pending or not attr("PetReady") then
            return
        end
        pending = true
        refresh()
        local ok, result = pcall(function()
            return remote:InvokeServer(
                action,
                attr("PetTier"),
                { PlotSessionId = attr("PlotSessionId"), MembershipRevision = attr("PlotMembershipRevision") }
            )
        end)
        pending = false
        feedback = if ok then result else "Try again"
        refresh()
        task.delay(2, function()
            feedback = ""
            refresh()
        end)
    end
    local connections: { RBXScriptConnection } = {}
    local cleanup: (() -> ())? = nil
    local function bind()
        local nextPanel: GuiObject? = nil
        local nextCard: GuiObject? = nil
        for _, desktop in Registry.Desktops(gui) do
            local content = Registry.Content(desktop)
            if content and Registry.ActiveRoot(desktop, gui) then
                local candidate = Registry.Child(content, "Panel:Helpers", { "Helpers", "Helpers_panel" }, "GuiObject")
                if candidate and candidate:IsA("GuiObject") then
                    nextPanel = candidate
                end
                local legacy = content:FindFirstChild("CarryCapacityCard", true)
                if legacy and legacy:IsA("GuiObject") then
                    nextCard = legacy
                end
            end
        end
        if nextPanel ~= panel then
            handle.Close()
            panel = nextPanel
            if panel then
                panel.Visible = false
            end
        end
        card = nextCard
        for _, connection in connections do
            connection:Disconnect()
        end
        table.clear(connections)
        if cleanup then
            cleanup()
            cleanup = nil
        end
        local root = panel or card
        if not root then
            return
        end
        local function wire(name: string, fn: () -> ())
            local button = control(root, name)
            if button then
                table.insert(
                    connections,
                    button.Activated:Connect(function()
                        fn()
                    end)
                )
            end
        end
        wire("Buy", function()
            request("Buy")
        end)
        wire("Equip", function()
            request(if (tonumber(attr("PetSlots")) or 0) > 0 then "Unequip" else "Equip")
        end)
        wire("Close", handle.Close)
        wire("Robux", function()
            if passPrice and attr("PetTier") == 0 then
                Market:PromptGamePassPurchase(player, Pets.PassId)
            end
        end)
        local host = root:FindFirstChild("HelperPreview", true)
        if host and host:IsA("GuiObject") then
            local preview = Instance.new("ViewportFrame")
            preview.BackgroundTransparency = 1
            preview.Size = UDim2.fromScale(1, 1)
            preview.Parent = host
            local disconnect = previewControls(preview)
            cleanup = function()
                disconnect()
                preview:Destroy()
            end
        end
        refresh()
    end
    local scheduled = false
    local function changed(obj: Instance)
        if scheduled then
            return
        end
        if
            obj.Name == "CarryCapacityCard"
            or obj.Name == "Helpers"
            or obj.Name == "Helpers_panel"
            or obj.Name == "HelperPreview"
            or obj:GetAttribute("BlenderUI") == "Panel:Helpers"
            or (
                (obj:IsA("GuiButton") or obj:IsA("TextLabel"))
                and ((panel and obj:IsDescendantOf(panel)) or (card and obj:IsDescendantOf(card)))
            )
        then
            scheduled = true
            task.defer(function()
                scheduled = false
                bind()
            end)
        end
    end
    gui.DescendantAdded:Connect(changed)
    gui.DescendantRemoving:Connect(changed)
    for _, key in
        {
            "PetReady",
            "PetTier",
            "PetSlots",
            "HelperCount",
            "PetServes",
            "PetLoadFailed",
            "PetSaveFailed",
            "PetPassChecked",
            "TutorialStage",
        }
    do
        player:GetAttributeChangedSignal(key):Connect(refresh)
    end
    bind()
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
