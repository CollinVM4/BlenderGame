-- Presentation-only: executes the actual exported action runtime, including its
-- wiring hook. Engine rendering remains a Studio smoke check.
local count = 0
local function check(value, message)
    assert(value, message)
    count += 1
end
local function signal()
    local callbacks = {}
    return {
        Connect = function(_, fn)
            local callback = { fn = fn, live = true }
            table.insert(callbacks, callback)
            return {
                Disconnect = function()
                    callback.live = false
                end,
            }
        end,
        Fire = function(_, ...)
            for _, callback in table.clone(callbacks) do
                if callback.live then
                    callback.fn(...)
                end
            end
        end,
    }
end
local function instance(class, name, parent, attributes)
    if
        externalMenus
        and attributes
        and (
            attributes.FigmaAction == "open"
            or attributes.FigmaAction == "toggle"
            or attributes.FigmaAction == "close"
        )
    then
        attributes.BlenderMenuAction = attributes.FigmaAction
        attributes.FigmaAction = nil
    end
    local self = {
        ClassName = class,
        Name = name,
        Parent = parent,
        Visible = true,
        Enabled = true,
        ChildAdded = signal(),
        children = {},
        attributes = attributes or {},
        Activated = signal(),
        DescendantAdded = signal(),
        DescendantRemoving = signal(),
        Destroying = signal(),
        AncestryChanged = signal(),
    }
    function self:IsA(want)
        return want == class
            or (want == "GuiButton" and (class == "TextButton" or class == "ImageButton"))
            or (
                want == "GuiObject"
                and (class == "Frame" or class == "CanvasGroup" or class == "TextButton" or class == "ImageButton")
            )
    end
    function self:GetChildren()
        return table.clone(self.children)
    end
    function self:GetDescendants()
        local result = {}
        for _, child in self.children do
            table.insert(result, child)
            for _, descendant in child:GetDescendants() do
                table.insert(result, descendant)
            end
        end
        return result
    end
    function self:GetAttribute(key)
        return self.attributes[key]
    end
    function self:FindFirstChild(key, recursive)
        for _, child in (if recursive then self:GetDescendants() else self.children) do
            if child.Name == key then
                return child
            end
        end
        return nil
    end
    function self:IsDescendantOf(ancestor)
        local current = self.Parent
        while current do
            if current == ancestor then
                return true
            end
            current = current.Parent
        end
        return false
    end
    if parent then
        table.insert(parent.children, self)
    end
    return self
end
function playerWait(self, name)
    return self:FindFirstChild(name)
end
local player = instance("Player", "Player")
player.CharacterAdded = signal()
player.WaitForChild = playerWait
local playerGui = instance("PlayerGui", "PlayerGui", player)
local detachedContainer = instance("Folder", "DetachedImports")
local playerScripts = instance("PlayerScripts", "PlayerScripts", player)
local client = instance("LocalScript", "Client", playerScripts)
local ui = instance("Folder", "UI", client)
playerScripts.WaitForChild, client.WaitForChild, ui.WaitForChild = playerWait, playerWait, playerWait
instance("ModuleScript", "FramewispMenus", ui)
local tweenService = {
    Create = function()
        error("Main menus must not run a second visibility tween")
    end,
}
local game = {
    GetService = function(_, service)
        return if service == "Players" then { LocalPlayer = player } else tweenService
    end,
}
local tweenInfo = {
    new = function()
        return {}
    end,
}
local enum = { EasingStyle = { Back = 1, Quad = 2 }, EasingDirection = { Out = 1, In = 2 } }
local ids = { "Settings", "Upgrades", "Shop", "Index", "Cosmetics" }
local modules = {}
modules.NotificationBadge = {
    Attach = function()
        return function() end, function() end
    end,
}
local function loadModule(module)
    local name = if type(module) == "string" then module else module.Name
    if not modules[name] then
        local chunk = assert(loadstring(sources[name], name))
        setfenv(
            chunk,
            setmetatable({
                script = {
                    Parent = {
                        PanelManager = "PanelManager",
                        UIRegistry = "UIRegistry",
                        MenuNotifications = "MenuNotifications",
                        NotificationBadge = "NotificationBadge",
                    },
                },
                require = loadModule,
            }, { __index = getfenv() })
        )
        modules[name] = chunk()
    end
    return modules[name]
end
local manager = loadModule("PanelManager")

local function run(tagged, wrapped, semantic, detachMode)
    local mount = instance("Folder", "ImportMount", playerGui)
    local gui = instance("ScreenGui", "Framewisp", mount)
    local desktop = instance("Frame", "Be a Blender! Desktop", gui, { FW_Owned = true })
    local content = if wrapped then instance("CanvasGroup", "Be a Blender! DesktopContent", desktop) else desktop
    local top = instance("Frame", "TOP", content)
    local cash = instance("TextLabel", "{Coins}", top)
    cash.Text = "$1,234"
    local nav = instance("Frame", "LeftMenu", content)
    local rightNav = instance("CanvasGroup", "RightMenu", content)
    top.attributes.BlenderUI = "Panel:TOP" -- TOP stays excluded even with a panel tag.
    local panels, buttons, closes = {}, {}, {}
    local function panel(id)
        local p = instance(
            if semantic then "CanvasGroup" else "Frame",
            id .. (if tagged then "_panel" else ""),
            content,
            { FigmaAction = "panel" }
        )
        if semantic then
            p.attributes.BlenderUI = "Panel:" .. id
            p.Name = "Window " .. id
        end
        local header = instance("Frame", "Header", p)
        local close =
            instance("ImageButton", if tagged then "Close_close" else "Close", header, { FigmaAction = "close" })
        if semantic then
            close.attributes.BlenderUI = "Close"
            close.Name = "Dismiss"
        end
        return p, close
    end
    for _, id in ids do
        panels[id], closes[id] = panel(id)
        buttons[id] = instance(
            "TextButton",
            id .. (if tagged then "_button_open:" .. id else ""),
            nav,
            if tagged then {} else { FigmaAction = "open", FigmaActionParam = id }
        )
    end
    if semantic then
        desktop.attributes.BlenderUI = "Desktop"
        desktop.Name = "Redesigned Desktop"
        if content ~= desktop then
            content.attributes.BlenderUI = "Content"
            content.Name = "Redesigned Content"
        end
        nav.attributes.BlenderUI = "LeftMenu"
        nav.Name = "Navigation"
        for id, button in buttons do
            button.attributes.BlenderUI = "Toggle:" .. id
            button.Name = "Navigate " .. id
        end
    end
    local buy = instance("TextButton", "Buy", panels.Upgrades)
    local purchases = 0
    buy.Activated:Connect(function()
        purchases += 1
    end)
    local env = setmetatable(
        { script = { Parent = gui }, game = game, TweenInfo = tweenInfo, Enum = enum, require = loadModule },
        { __index = getfenv() }
    )
    if externalMenus then
        for _, button in buttons do
            button.attributes.FigmaAction = nil
        end
        for _, button in closes do
            button.attributes.FigmaAction = nil
        end
        loadModule("FramewispMenus").Attach(gui, player)
    end
    local actions = assert(loadstring(actionSource))
    setfenv(actions, env)
    actions()
    -- Repeated initialization must not stack navigation handlers.
    loadModule("FramewispMenus").Attach(gui, player)
    local function only(id)
        for _, candidate in ids do
            check(panels[candidate].Visible == (candidate == id), candidate .. " visibility")
        end
        check(
            desktop.Visible and top.Visible and nav.Visible and rightNav.Visible and cash.Text == "$1,234",
            "HUD preserved"
        )
    end
    only(nil)
    buttons.Shop.Activated:Fire()
    only("Shop")
    buttons.Index.Activated:Fire()
    only("Index")
    buttons.Upgrades.Activated:Fire()
    only("Upgrades")
    buttons.Settings.Activated:Fire()
    only("Settings")
    buttons.Upgrades.Activated:Fire()
    only("Upgrades")
    buy.Activated:Fire()
    check(purchases == 1, "Buy functionality preserved")
    for _, id in ids do
        buttons[id].Activated:Fire()
        if id == "Upgrades" then -- The loop entered with Upgrades closed by Settings.
            only("Upgrades")
        else
            only(id)
        end
        buttons[id].Activated:Fire()
        only(nil)
        buttons[id].Activated:Fire()
        closes[id].Activated:Fire()
        only(nil)
    end
    buttons.Settings.Activated:Fire()
    -- Decorative insertion must preserve a menu the player intentionally opened.
    local decoration = instance("Frame", "Decoration", panels.Settings)
    gui.DescendantAdded:Fire(decoration)
    only("Settings")
    player.CharacterAdded:Fire()
    only(nil)
    -- Replace a panel with a complete imported subtree while retaining the HUD.
    local old = panels.Upgrades
    gui.DescendantRemoving:Fire(old)
    table.remove(content.children, table.find(content.children, old))
    old.Parent = nil
    panels.Upgrades, closes.Upgrades = panel("Upgrades")
    gui.DescendantAdded:Fire(panels.Upgrades)
    only(nil)
    gui.DescendantAdded:Fire(closes.Upgrades) -- repeated import notifications
    gui.DescendantAdded:Fire(buttons.Upgrades)
    gui.DescendantAdded:Fire(buttons.Upgrades)
    buttons.Upgrades.Activated:Fire()
    only("Upgrades")
    closes.Upgrades.Activated:Fire()
    only(nil)
    local oldButton = buttons.Settings
    gui.DescendantRemoving:Fire(oldButton)
    table.remove(nav.children, table.find(nav.children, oldButton))
    oldButton.Parent = nil
    buttons.Settings = instance("TextButton", "Settings", nav, { FigmaAction = "open", FigmaActionParam = "Settings" })
    gui.DescendantAdded:Fire(buttons.Settings)
    oldButton.Activated:Fire()
    only(nil)
    buttons.Settings.Activated:Fire()
    only("Settings")
    -- Script-generated menus share the singleton used by the imported script.
    local generatedVisible = false
    local generated = manager.Register("Generated", {
        Open = function()
            generatedVisible = true
        end,
        Close = function()
            generatedVisible = false
        end,
    })
    generated.Open()
    only(nil)
    check(generatedVisible, "generated menu closes imported menu")
    buttons.Index.Activated:Fire({ UserInputType = "Touch" })
    only("Index")
    check(not generatedVisible, "touch opening closes generated menu")
    for i = 1, 50 do
        buttons.Upgrades.Activated:Fire({ UserInputType = "Touch" })
        buttons.Index.Activated:Fire({ UserInputType = "Touch" })
        buttons.Cosmetics.Activated:Fire({ UserInputType = "Touch" })
    end
    only("Cosmetics")
    closes.Cosmetics.Activated:Fire({ UserInputType = "Touch" })
    only(nil)
    generated.Destroy()
    player.CharacterAdded:Fire()
    only(nil)
    -- Detach an OPEN root without Destroy. Check real parent relationships,
    -- including a move to a non-nil parent and removal of its ancestor.
    buttons.Upgrades.Activated:Fire()
    only("Upgrades")
    -- Moving within the owning PlayerGui must preserve the open menu.
    local nextMount = instance("Folder", "ReplacementMount", playerGui)
    table.remove(mount.children, table.find(mount.children, gui))
    gui.Parent = nextMount
    table.insert(nextMount.children, gui)
    mount = nextMount
    gui.AncestryChanged:Fire(gui, mount)
    only("Upgrades")
    if detachMode == "ancestor" or detachMode == "ancestorNil" then
        mount.Parent = if detachMode == "ancestor" then detachedContainer else nil
        if mount.Parent then
            table.insert(mount.Parent.children, mount)
        end
        table.remove(playerGui.children, table.find(playerGui.children, mount))
        gui.AncestryChanged:Fire(mount, mount.Parent)
    else
        table.remove(mount.children, table.find(mount.children, gui))
        gui.Parent = if detachMode == "reparent" then detachedContainer else nil
        if gui.Parent then
            table.insert(gui.Parent.children, gui)
        end
        gui.AncestryChanged:Fire(gui, gui.Parent)
    end
    only(nil)
    check(manager.GetActive() == nil, "detach releases active panel ownership")
    buttons.Upgrades.Activated:Fire()
    closes.Upgrades.Activated:Fire()
    only(nil)
    -- Retired roots must not participate in respawn or initialize inserted UI.
    panels.Upgrades.Visible = true
    player.CharacterAdded:Fire()
    check(panels.Upgrades.Visible, "respawn leaves detached root untouched")
    panels.Upgrades.Visible = false
    local inserted = panel("Settings")
    gui.DescendantAdded:Fire(inserted)
    check(inserted.Visible, "detached root no longer initializes UI descendants")
    local replacementVisible = true
    local replacement = manager.Register("Replacement", {
        Open = function()
            replacementVisible = true
        end,
        Close = function()
            replacementVisible = false
        end,
    })
    replacement.Open()
    buttons.Upgrades.Activated:Fire()
    player.CharacterAdded:Fire()
    check(
        replacementVisible and manager.GetActive() == "Replacement",
        "old navigation and respawn cannot close replacement menu"
    )
    -- Reattachment is explicit: bind this root again and resume its existing
    -- Framewisp delegation hook without running generated scripts a second time.
    if gui.Parent then
        table.remove(gui.Parent.children, table.find(gui.Parent.children, gui))
    end
    gui.Parent = playerGui
    table.insert(playerGui.children, gui)
    table.remove(content.children, table.find(content.children, inserted))
    inserted.Parent = nil
    loadModule("FramewispMenus").Attach(gui, player)
    loadModule("FramewispMenus").Attach(gui, player)
    only(nil)
    buttons.Upgrades.Activated:Fire()
    only("Upgrades")
    check(not replacementVisible, "reattached root shares panel ownership")
    buttons.Upgrades.Activated:Fire()
    only(nil)
    -- The retained generated hook also handles later inserted buttons once,
    -- rather than falling through to generated, independent visibility tweens.
    local newNavigation =
        instance("TextButton", "Upgrades", nav, { FigmaAction = "open", FigmaActionParam = "Upgrades" })
    gui.DescendantAdded:Fire(newNavigation)
    newNavigation.Activated:Fire()
    only("Upgrades")
    newNavigation.Activated:Fire()
    only(nil)
    buttons.Settings.Activated:Fire()
    only("Settings")
    player.CharacterAdded:Fire()
    only(nil)
    replacement.Destroy()
    gui.Destroying:Fire()
    buttons.Upgrades.Activated:Fire()
    only(nil)
    return gui
end
run(false, true)
run(true, false, false, "reparent")
-- A reconstructed GUI must start closed with fresh functioning navigation.
run(false, false)
run(false, true, true, "ancestor")
run(false, true, false, "ancestorNil")
-- Card3D keeps navigation outside the main ScreenGui, before or after Attach.
local function reparent(object, parent)
    if object.Parent then
        table.remove(object.Parent.children, table.find(object.Parent.children, object))
    end
    object.Parent = parent
    if parent then
        table.insert(parent.children, object)
    end
end
for _, rootClass in { "SurfaceGui", "ScreenGui" } do
    for _, order in { "existing", "late", "moved" } do
        playerGui.children = {}
        local gui = instance("ScreenGui", "Framewisp", playerGui)
        local desktop = instance("CanvasGroup", "Be a Blender! Desktop", gui)
        local panels, buttons = {}, {}
        local nav = instance("CanvasGroup", "LeftMenu", desktop)
        local right = instance("CanvasGroup", "RightMenu", desktop)
        for _, id in { "Upgrades", "Index", "Shop", "Settings" } do
            panels[id] = instance("Frame", id, desktop)
            buttons[id] = instance(
                "TextButton",
                id,
                if id == "Shop" or id == "Settings" then right else nav,
                { FigmaAction = "open", FigmaActionParam = id }
            )
        end
        local root = instance(rootClass, "FramewispCard3D_LeftMenu", if order == "existing" then playerGui else nil)
        if order == "existing" then
            reparent(nav, root)
        end
        local binding = loadModule("FramewispMenus").Attach(gui, player)
        if order ~= "existing" then
            reparent(root, playerGui)
            playerGui.ChildAdded:Fire(root)
            gui.DescendantRemoving:Fire(nav)
            reparent(nav, root)
            root.DescendantAdded:Fire(nav)
        end
        for _, id in { "Upgrades", "Index", "Shop", "Settings" } do
            check(binding.Wire(buttons[id]), rootClass .. " " .. order .. " navigation claimed: " .. id)
            buttons[id].Activated:Fire()
            check(panels[id].Visible, order .. " opens " .. id)
            buttons[id].Activated:Fire()
            check(not panels[id].Visible, order .. " closes " .. id)
        end
        -- No navigation ancestor: the walk must terminate beyond the Card3D root.
        local nonNav = instance("TextButton", "Index", root)
        root.DescendantAdded:Fire(nonNav)
        check(not binding.Wire(nonNav), "Card3D fallback still requires navigation or semantic action")
        for _, name in { "Unrelated", "OtherFramewispCard3D_LeftMenu" } do
            local unrelated = instance(rootClass, name, playerGui)
            local otherNav = instance("CanvasGroup", "LeftMenu", unrelated)
            local button = instance("TextButton", "Index", otherNav, { BlenderUI = "Toggle:Index" })
            playerGui.ChildAdded:Fire(unrelated)
            check(not binding.Wire(button), "unrelated " .. rootClass .. " is not claimed")
            button.Activated:Fire()
            check(not panels.Index.Visible, "unrelated button cannot open panel")
        end
        local later = instance("TextButton", "Index", nav)
        root.DescendantAdded:Fire(later)
        later.Activated:Fire()
        check(panels.Index.Visible, "late Card3D descendant opens panel")
        manager.CloseAll()
        root.DescendantRemoving:Fire(later)
        reparent(later, nil)
        later.Activated:Fire()
        check(not panels.Index.Visible, "removed Card3D descendant does nothing")
        root.DescendantRemoving:Fire(nav)
        reparent(nav, nil)
        buttons.Upgrades.Activated:Fire()
        check(not panels.Upgrades.Visible, "removed Card3D subtree does nothing")
        reparent(nav, root)
        root.DescendantAdded:Fire(nav)
        buttons.Index.Activated:Fire()
        check(panels.Index.Visible, "returning Card3D subtree rewires")
        player.CharacterAdded:Fire()
        check(not panels.Index.Visible, "respawn closes Card3D-opened panel")
        -- Guard retained callbacks even if the host leaves PlayerGui as a whole.
        reparent(root, nil)
        buttons.Index.Activated:Fire()
        check(not panels.Index.Visible, "detached Card3D host cannot activate")
        reparent(root, playerGui)
        gui.Destroying:Fire()
        buttons.Index.Activated:Fire()
        check(not panels.Index.Visible, "stopped binding disconnects Card3D actions")
    end
end
do
    local gui = instance("PlayerGui", "PlayerGui")
    local nav = instance("Frame", "LeftMenu", gui)
    local fallback = instance("TextButton", "Paw", gui)
    local raw = instance("ImageButton", "Pet_button_smooth", nav)
    local other = instance("TextButton", "Pet", gui)
    local opened = false
    local handle = manager.Register("Helpers", {
        Open = function()
            opened = true
        end,
        Close = function()
            opened = false
        end,
    })
    loadModule("HelperButton").Attach(gui, fallback, handle.Toggle)
    check(not fallback.Visible, "existing Figma paw suppresses fallback")
    other.Activated:Fire()
    check(not opened, "unrelated Pet button ignored")
    raw.Activated:Fire()
    check(opened, "raw layer opens Helpers")
    gui.DescendantRemoving:Fire(raw)
    reparent(raw, nil)
    raw.Activated:Fire()
    check(opened and fallback.Visible, "detached paw stops toggling and restores fallback")
    local exported = instance("TextButton", "Pet", nav)
    gui.DescendantAdded:Fire(exported)
    gui.DescendantAdded:Fire(exported)
    exported.Activated:Fire({ UserInputType = "Touch" })
    check(not opened and not fallback.Visible, "late exported paw toggles once")
    exported.Activated:Fire()
    check(opened, "exported paw reopens Helpers")
    handle.Destroy()
end
-- Use the real helper controller with a legacy card, followed by a new desktop panel.
do
    local owner = instance(
        "Player",
        "Tester",
        nil,
        { PetTier = 0, PetSlots = 0, PetReady = true, PlotSessionId = "plot", PlotMembershipRevision = 4 }
    )
    local gui = instance("PlayerGui", "PlayerGui", owner)
    owner.WaitForChild = playerWait
    local changes = {}
    function owner:GetAttributeChangedSignal(name)
        changes[name] = changes[name] or signal()
        return changes[name]
    end
    local calls = {}
    local storage = { Shared = { Constants = { Pets = "Pets" }, MoneyFormat = "MoneyFormat" } }
    function storage:WaitForChild(name)
        return {
            InvokeServer = function(_, action, tier, ctx)
                table.insert(calls, { action, tier, ctx })
                return ""
            end,
        }
    end
    local services = { Players = { LocalPlayer = owner }, ReplicatedStorage = storage }
    local root = instance("ScreenGui", "Framewisp", gui)
    local desktop = instance("CanvasGroup", "Be a Blender! Desktop", root)
    local nav = instance("Frame", "LeftMenu", desktop)
    local paw = instance("TextButton", "Pet", nav)
    local upgrades = instance("Frame", "Upgrades", desktop)
    local card = instance("CanvasGroup", "CarryCapacityCard", upgrades)
    local legacyBuy = instance("TextButton", "Buy", card)
    local price = instance("TextLabel", "PurchasePrice", card)
    local up = manager.Register("Upgrades", {
        Open = function()
            upgrades.Visible = true
        end,
        Close = function()
            upgrades.Visible = false
        end,
    })
    local client = assert(loadstring(sources.PetsController, "PetsController"))
    modules.StorageMuncher = { Start = function() end }
    setfenv(
        client,
        setmetatable({
            script = {
                Parent = {
                    Parent = {
                        UI = { UIRegistry = "UIRegistry", PanelManager = "PanelManager", HelperButton = "HelperButton" },
                    },
                    StorageMuncher = "StorageMuncher",
                },
            },
            game = {
                GetService = function(_, key)
                    return services[key]
                end,
            },
            task = {
                defer = function(fn)
                    fn()
                end,
                delay = function() end,
            },
            require = loadModule,
        }, { __index = getfenv() })
    )
    client().Init()
    paw.Activated:Fire()
    check(
        upgrades.Visible and card.Visible and price.Text == "$2,500",
        "paw opens authored upgrade card before panel arrives"
    )
    legacyBuy.Activated:Fire()
    check(
        #calls == 1 and calls[1][1] == "Buy" and calls[1][2] == 0 and calls[1][3].MembershipRevision == 4,
        "purchase sends tier and plot context"
    )
    owner.attributes.PetTier = 1
    changes.PetTier:Fire()
    local panel = instance("Frame", "Helpers", desktop)
    local buy = instance("TextButton", "Buy", panel)
    local title = instance("TextLabel", "BuyLabel", buy)
    local close = instance("TextButton", "Close", panel)
    gui.DescendantAdded:Fire(panel)
    gui.DescendantAdded:Fire(buy)
    check(not panel.Visible and not card.Visible and title.Text == "UPGRADE", "imported panel retires legacy card")
    paw.Activated:Fire()
    check(panel.Visible and not upgrades.Visible, "paw opens authored panel exclusively")
    legacyBuy.Activated:Fire()
    buy.Activated:Fire()
    check(#calls == 2 and calls[2][2] == 1, "only current button can buy once")
    close.Activated:Fire()
    check(not panel.Visible, "designer close control works")
    up.Destroy()
end
print("Framewisp menus: " .. count .. " checks passed")
