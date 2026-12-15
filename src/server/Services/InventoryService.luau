--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Constants.Economy)
local Upgrades = require(Shared.Constants.Upgrades)
local BatConfig = require(Shared.Constants.BatConfig)
local Types = require(Shared.Types)
local Item = require(Shared.IngredientItem)
local IngredientName = require(Shared.IngredientName)
local WorldUtil = require(script.Parent.WorldUtil)
local CarryPresentation = require(script.Parent.IngredientCarryPresentation)
local IngredientThrow = require(script.Parent.IngredientThrow)
local GameplaySfx = require(script.Parent.GameplaySfxService)
local SmoothieItem = require(script.Parent.SmoothieItem)
local SmoothieGeometry = require(script.Parent.SmoothieGeometry)
local InventoryService = {}
local MovementService = require(script.Parent.MovementService)
local deps: any
local carried: { [Player]: { [string]: { Types.IngredientItem } } } = {}
local stashes: { [Player]: { [number]: Types.StashSlot } } = {}
local stashChanged = Instance.new("BindableEvent")
InventoryService.StashChanged = stashChanged.Event
local releaseAt: { [Player]: number } = {}
local starterSessions: { [string]: Player } = {}
local StarterStash = require(script.Parent.StarterStash)
local StashPersistence = require(script.Parent.StashPersistence)
local StashRecords = require(script.Parent.StashRecords)
local stashProfiles: { [string]: any } = {}
local restoring: { [Player]: boolean } = {}
local persistenceConnection: RBXScriptConnection? = nil
local function writable(owner: Player): boolean
    local id = deps.TycoonService.GetSessionId(owner)
    local profile = if id then stashProfiles[id] else nil
    return not restoring[owner] and (not profile or StashPersistence.IsWritable(profile))
end
local thrownIngredients: { [Player]: { { Object: Instance, ObserveAfter: number, SessionId: string? } } } = {}
local StashConfig = Economy.NormalStash
local StashSlots = require(script.Parent.StashSlots)
local StashValue = require(script.Parent.StashValue)
local function ingredientSlotCapacity(): number
    return StashConfig.IngredientCapacity
end

local raids: { [string]: { RaidEndsAt: number, ProtectionEndsAt: number } } = {}
local stashBusy: { [Player]: boolean } = {}
local stashRequests: { [Player]: { Id: number, NextAt: number } } = {}
type HeldItem = {
    Item: Types.IngredientItem?,
    AnnouncementOwnership: Types.AnnouncementOwnership?,
    Tool: Tool,
    CarryItemId: number,
    VisualHost: Model?,
    ItemType: "Ingredient" | "Smoothie",
    Id: string?,
    Smoothie: Types.SmoothieData?,
    Root: BasePart,
    ClearVisual: () -> (),
    Height: number,
    ShiftDown: ((number) -> ())?,
    Releasing: boolean,
    Destroying: boolean,
    Connections: { RBXScriptConnection },
}
local held: { [Player]: { HeldItem } } = {}
local nextCarryItemId = 0
-- Prepared Lucky grants are synchronous and private to this module. Discovery
-- is deferred until the entire batch commits; rollback removes only new records.
local preparedGrants: { [Player]: { [string]: { Instance } } } = {}
local function topItem(player: Player): HeldItem?
    local stack = held[player]
    return if stack then stack[#stack] else nil
end
local switching: { [Player]: boolean } = {}
local function selectedItem(player: Player): HeldItem?
    local stack = held[player] or {}
    for index = #stack, 1, -1 do
        if stack[index].Tool.Parent == player.Character then
            return stack[index]
        end
    end
    return nil
end
-- Client IDs are preferences, never ownership proof. Only this player's live records qualify.
local function resolveActionItem(player: Player, requestedCarryItemId: any?, newestFirst: boolean?): HeldItem?
    local stack: { HeldItem } = held[player] or {}
    local function available(item: HeldItem): boolean
        return not item.Releasing and not item.Destroying
    end
    local selected = selectedItem(player)
    -- Smoothies keep their existing exact equipped selection, independent of ingredient hints.
    if selected and selected.ItemType == "Smoothie" and available(selected) then
        return selected
    end
    local requested = if newestFirst then nil else requestedCarryItemId
    if not newestFirst and requested == nil and selected and selected.ItemType == "Ingredient" then
        requested = selected.Tool:GetAttribute("CarryItemId")
    end
    if type(requested) == "number" and requested == requested and requested > 0 and requested % 1 == 0 then
        for _, item in stack do
            if item.CarryItemId == requested and item.ItemType == "Ingredient" and available(item) then
                return item
            end
        end
    end
    for index = #stack, 1, -1 do
        local item = stack[index]
        if item.ItemType == "Ingredient" and available(item) then
            return item
        end
    end
    return nil
end
local function equipTool(player: Player, humanoid: Humanoid, tool: Tool)
    switching[player] = true
    humanoid:EquipTool(tool)
    switching[player] = nil
end
function InventoryService.GetCarryCount(player: Player): number
    return #(held[player] or {})
end
function InventoryService.GetCarryCapacity(_player: Player): number
    return Upgrades.CarryCapacity[1].Value
end
-- Helper cargo never owns a Tool. Only promotion into the three player slots creates one.
local cargo: { [Player]: { Types.IngredientItem } } = {}
local displays: { [Player]: Model } = {}
local refill: (Player) -> ()
function InventoryService.GetFreeIngredientSlots(player: Player): number
    local capacity = tonumber(player:GetAttribute("PetSlots")) or 0
    return InventoryService.GetCarryCapacity(player)
        - InventoryService.GetCarryCount(player)
        + math.max(0, capacity - #(cargo[player] or {}))
end
local function hasRoom(player: Player, handsOnly: boolean): boolean
    return InventoryService.GetCarryCount(player) < InventoryService.GetCarryCapacity(player)
        or (not handsOnly and InventoryService.GetFreeIngredientSlots(player) > 0)
end

local function syncHeld(player: Player)
    -- These attributes describe the action target, including unequipped ingredient fallback.
    local top = resolveActionItem(player)
    player:SetAttribute("HeldIngredientId", if top and top.ItemType == "Ingredient" then top.Id else nil)
    player:SetAttribute("HeldItemType", if top then top.ItemType else nil)
    local hasSmoothie = false
    local stack = held[player]
    if stack then
        for _, item in stack do
            hasSmoothie = hasSmoothie or item.ItemType == "Smoothie"
        end
    end
    player:SetAttribute("HasSmoothie", hasSmoothie)
    player:SetAttribute("CarryCount", InventoryService.GetCarryCount(player))
    CarryPresentation.RefreshValue(player, stack or {})
    if deps.PetService then
        deps.PetService.RefreshSpeed(player)
    end
end
function InventoryService.RefreshCarry(player: Player)
    syncHeld(player)
end
local function removeAt(player: Player, index: number?)
    local stack = held[player]
    if not stack then
        return
    end
    local removedIndex = index or #stack
    local record = table.remove(stack, removedIndex)
    if not record then
        return
    end
    for _, connection in record.Connections do
        connection:Disconnect()
    end
    if #stack == 0 then
        held[player] = nil
    end
    for i = removedIndex, #stack do
        local item = stack[i]
        if item.ShiftDown then
            item.ShiftDown(record.Height)
        end
    end
    local wasEquipped = record.Tool.Parent == player.Character
    record.ClearVisual()
    if record.VisualHost then
        record.VisualHost:Destroy()
    end
    if not record.Destroying then
        record.Tool:Destroy()
    end
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if wasEquipped and #stack > 0 and humanoid and humanoid.Health > 0 and not switching[player] then
        local nextItem = stack[#stack]
        -- Continue the ingredient stack when removing its selected slot in mixed carry.
        if record.ItemType == "Ingredient" then
            for i = #stack, 1, -1 do
                if stack[i].ItemType == "Ingredient" then
                    nextItem = stack[i]
                    break
                end
            end
        end
        equipTool(player, humanoid, nextItem.Tool)
    end
    syncHeld(player)
end
local function removeTop(player: Player)
    removeAt(player)
end

-- Authorization for the loose-world pickup context only. Never use this owner rule
-- as a global inventory-transfer policy: stash acquisition must separately validate
-- its server-owned slot/protection state before granting a unit or held reservation.
-- No caller-supplied owner, slot attributes, or "allow stealing" flag grants rights here.
local function getLoosePickupRecord(player: Player, object: Instance): { Id: string, Item: Types.IngredientItem }?
    local record = deps.IngredientService.GetRecord(object)
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if
        not record
        or not record.Claimable
        or (record.Owner ~= nil and record.Owner ~= player)
        or not humanoid
        or humanoid.Health <= 0
        or not WorldUtil.Near(player, object, Economy.InteractionDistance)
    then
        return nil
    end
    return record
end

function InventoryService.ClearHeld(player: Player)
    while topItem(player) do
        removeTop(player)
    end
    syncHeld(player)
end

-- Spawn is synchronous. Keep reservations through fallible geometry preparation;
-- ingredient throws clear/reflow carry before publishing the new physical object.
local function scatterPart(player: Player, object: Instance, part: BasePart, scatter: Vector3)
    local tuning = BatConfig.Scatter
    part.AssemblyLinearVelocity = scatter
            * (tuning.HorizontalMin + math.random() * (tuning.HorizontalMax - tuning.HorizontalMin))
        + Vector3.new(0, tuning.UpwardMin + math.random() * (tuning.UpwardMax - tuning.UpwardMin), 0)
    if player.Character then
        IngredientThrow.IgnoreCharacter(object, player.Character)
    end
end

local function releaseHeld(
    player: Player,
    throwing: boolean,
    dropIndex: number?,
    itemIndex: number?,
    scatter: Vector3?
): Instance?
    local record = if itemIndex then (held[player] or {})[itemIndex] else topItem(player)
    if not record or record.Releasing then
        return nil
    end
    record.Releasing = true
    if throwing and not record.Smoothie then
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not character or not root or not root:IsA("BasePart") then
            record.Releasing = false
            return nil
        end
        local at = IngredientThrow.Origin(root)
        local object = deps.IngredientService.Spawn(record.Id :: string, at, nil, true, {
            Item = record.Item,
            FeedingActor = player,
            FeedingSessionId = deps.TycoonService.GetSessionId(player),
            PrepareSpawn = function(prepared: Instance): CFrame?
                local origin, reason = IngredientThrow.FindOrigin(root, character, prepared)
                IngredientThrow.Trace(player, "placement: " .. reason)
                if origin then
                    at = origin
                end
                return origin
            end,
            BeforePublish = function(prepared: Instance)
                if deps.AnnouncementService then
                    deps.AnnouncementService.TrackWorld(prepared, record.AnnouncementOwnership)
                end
                removeAt(player, itemIndex)
                IngredientThrow.IgnoreCharacter(prepared, character)
            end,
        })
        if not object then
            record.Releasing = false
            return nil
        end
        local part = WorldUtil.Part(object)
        if part then
            part.AssemblyLinearVelocity = at.LookVector * 25 + Vector3.new(0, 18, 0)
        end
        if player:GetAttribute("TutorialActive") == true then
            InventoryService.HasIngredientInFlight(player)
            local pending = thrownIngredients[player] or {}
            thrownIngredients[player] = pending
            table.insert(pending, {
                Object = object,
                ObserveAfter = os.clock() + 0.25,
                SessionId = deps.TycoonService.GetSessionId(player),
            })
        end
        return object
    end
    -- Retain the original character root for death/removal, even after Character changes.
    local at = record.Root.CFrame
    -- The held[player] reservation is exclusive only while carried. Both drop
    -- and throw release ownership so anyone can claim the loose world unit.
    local offset = if throwing then CFrame.new(0, 1, -3) else CFrame.new(((dropIndex or 1) - 1) * 2, 2, -3)
    local spawnAt = if scatter
        then CFrame.new(
            at.Position + scatter * BatConfig.Scatter.SpawnRadius + Vector3.new(0, BatConfig.Scatter.SpawnHeight, 0)
        )
        else at * offset
    local object = if record.Smoothie
        then deps.SmoothieWorldItemService.Spawn(record.Smoothie, at * offset)
        else deps.IngredientService.Spawn(record.Id :: string, spawnAt, nil, true, {
            Item = record.Item,
            FeedingActor = player,
            FeedingSessionId = deps.TycoonService.GetSessionId(player),
        })
    if not object then
        record.Releasing = false
        return nil
    end
    if deps.AnnouncementService then
        deps.AnnouncementService.TrackWorld(object, record.AnnouncementOwnership)
    end
    removeAt(player, itemIndex)
    local part = WorldUtil.Part(object)
    if part and throwing then
        part.AssemblyLinearVelocity = at.LookVector * 25 + Vector3.new(0, 18, 0)
    elseif part and scatter then
        scatterPart(player, object, part, scatter)
    end
    return object
end

-- Forced drops drain held ingredients and helper cargo together. Smoothies stay reserved.
function InventoryService.DropCarriedIngredients(player: Player, reason: string?, away: Vector3?): number
    local dropped = 0
    local count = 0
    local stack: { HeldItem } = held[player] or {}
    for _, record in stack do
        if record.ItemType == "Ingredient" then
            count += 1
        end
    end
    local flat = if away then Vector3.new(away.X, 0, away.Z) else Vector3.new(0, 0, -1)
    local direction: Vector3 = if flat.Magnitude > 0.001 then flat.Unit else Vector3.new(0, 0, -1)
    local items: { Types.IngredientItem } = cargo[player] or {}
    count += #items
    local function nextDirection(): Vector3?
        if reason ~= "BatStun" then
            return nil
        end
        local angle = ((dropped + 0.2 + math.random() * 0.6) / math.max(count, 1) - 0.5)
            * math.rad(BatConfig.Scatter.FanAngle)
        return direction * math.cos(angle) + Vector3.new(-direction.Z, 0, direction.X) * math.sin(angle)
    end
    for index = #(held[player] or {}), 1, -1 do
        local record = (held[player] or {})[index]
        if record and record.ItemType == "Ingredient" then
            local scatter = nextDirection()
            if releaseHeld(player, false, dropped + 1, index, scatter) then
                dropped += 1
            end
        end
    end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if #items > 0 and root and root:IsA("BasePart") then
        for i = #items, 1, -1 do
            local unit = items[i]
            local scatter = nextDirection()
            local at = if scatter
                then CFrame.new(
                    root.CFrame.Position
                        + scatter * BatConfig.Scatter.SpawnRadius
                        + Vector3.new(0, BatConfig.Scatter.SpawnHeight, 0)
                )
                else root.CFrame * CFrame.new(dropped * 2, 2, -3)
            local object = deps.IngredientService.Spawn(unit.IngredientId, at, nil, true, { Item = unit })
            if object then
                table.remove(items, i)
                dropped += 1
                if deps.AnnouncementService then
                    deps.AnnouncementService.TrackWorld(object, unit.AnnouncementOwnership)
                end
                local part = WorldUtil.Part(object)
                if part and scatter then
                    scatterPart(player, object, part, scatter)
                end
            end
        end
        InventoryService.RefreshHelper(player)
    end
    return dropped
end

function InventoryService.DropHeld(player: Player): Instance?
    local first: Instance? = nil
    local count = InventoryService.GetCarryCount(player)
    for index = count, 1, -1 do
        local record = (held[player] or {})[index]
        if not record then
            break
        end
        local object = releaseHeld(player, false, count - index + 1, index)
        if not object then
            break
        end
        first = first or object
    end
    return first
end

-- Release all carried items before clearing any remaining character reservations.
function InventoryService.CleanupCharacter(player: Player)
    InventoryService.DropHeld(player)
    InventoryService.ClearHeld(player)
end

-- Exact selected identity takes priority; unselected/invalid ingredient hints use newest-first.
function InventoryService.ThrowHeld(player: Player, requestedCarryItemId: any?, newestFirst: boolean?): Instance?
    if not MovementService.CanPerformGameplayAction(player) then
        IngredientThrow.Trace(player, "rejected: gameplay action disabled")
        return nil
    end
    -- Input prefers the equipped item, with the newest available ingredient as fallback.
    local record = resolveActionItem(player, requestedCarryItemId, newestFirst)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if not record or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
        IngredientThrow.Trace(
            player,
            "rejected: "
                .. (
                    if not record
                        then "no valid held item"
                        elseif not root or not root:IsA("BasePart") then "missing character root"
                        else "missing/dead humanoid"
                )
        )
        return nil
    end
    IngredientThrow.Trace(
        player,
        "resolved held item=" .. tostring(record.Id) .. " carryId=" .. tostring(record.CarryItemId)
    )
    if player:GetAttribute("ThrowDebug") == true then
        local selected = selectedItem(player)
        IngredientThrow.Trace(
            player,
            "selection carryId="
                .. tostring(if selected then selected.CarryItemId else nil)
                .. " matchesThrown="
                .. tostring(selected == record)
                .. " newestFirst="
                .. tostring(newestFirst)
                .. " authoritativeCount="
                .. tostring(InventoryService.GetCarryCount(player))
        )
    end
    local object = releaseHeld(player, true, nil, table.find(held[player], record))
    if object then
        refill(player)
    end
    if object and record.ItemType == "Ingredient" then
        GameplaySfx.Emit("IngredientThrow", (object :: any):GetPivot().Position)
    end
    IngredientThrow.Trace(
        player,
        if object
            then "published world item; carryCount=" .. tostring(InventoryService.GetCarryCount(player))
            else "rejected: release/spawn failed; inventory retained"
    )
    return object
end

-- Private synchronous equip path shared by loose pickup and stash withdrawal.
-- onCommitted fires the instant the reservation enters the authoritative held
-- stack, before Tool parenting/EquipTool presentation work runs.
local function equipVisual(
    player: Player,
    id: string?,
    visual: Instance,
    smoothie: Types.SmoothieData?,
    onCommitted: (() -> ())?,
    announcementOwnership: Types.AnnouncementOwnership?,
    ingredientItem: Types.IngredientItem?,
    promoting: boolean?
): boolean
    local backpack = player:FindFirstChildOfClass("Backpack")
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if
        not hasRoom(player, smoothie ~= nil or promoting == true)
        or not backpack
        or not humanoid
        or humanoid.Health <= 0
        or not root
        or not root:IsA("BasePart")
    then
        visual:Destroy()
        return false
    end
    if InventoryService.GetCarryCount(player) >= InventoryService.GetCarryCapacity(player) then
        visual:Destroy()
        if not ingredientItem or not id then
            return false
        end
        local items = cargo[player] or {}
        cargo[player] = items
        ingredientItem.AnnouncementOwnership = announcementOwnership
        table.insert(items, ingredientItem)
        if not preparedGrants[player] then
            InventoryService.RefreshHelper(player)
            if deps.DiscoveryService then
                deps.DiscoveryService.DiscoverIngredient(player, id)
            end
        end
        if onCommitted then
            onCommitted()
        end
        return true
    end
    local stack: { HeldItem } = held[player] or {}
    local tool = if smoothie then visual :: Tool else Instance.new("Tool")
    nextCarryItemId += 1
    if smoothie then
        tool.Name = "Smoothie"
    else
        local definition = deps.IngredientService.GetDefinition(id)
        tool.Name = IngredientName.Resolve(
            id :: string,
            definition.DisplayName or (id :: string),
            ingredientItem and ingredientItem.SourceUserId,
            ingredientItem and ingredientItem.SourceDisplayName
        )
        if ingredientItem then
            Item.ApplySourceMetadata(tool, ingredientItem)
            Item.ApplySourceMetadata(visual, ingredientItem)
        end
        tool:SetAttribute("IngredientId", id)
        tool:SetAttribute("CarryItemId", nextCarryItemId)
        tool:SetAttribute("ItemType", "Ingredient")
    end
    tool.CanBeDropped = false
    tool.RequiresHandle = smoothie ~= nil
    local height = 0
    for _, item in stack do
        if item.ItemType == "Ingredient" then
            height += item.Height
        end
    end
    local clearVisual: () -> () = function() end
    local itemHeight = 0
    local shiftDown: ((number) -> ())? = nil
    local visualHost = if smoothie then nil else Instance.new("Model")
    if visualHost then
        visualHost.Name = "IngredientCarryVisuals"
        visualHost:SetAttribute("CarryItemId", nextCarryItemId)
        visualHost.Parent = root.Parent
        local _visualOffset
        _visualOffset, clearVisual, itemHeight, shiftDown = CarryPresentation.Attach(visual, visualHost, root, height)
    end
    local reservation: HeldItem = {
        AnnouncementOwnership = announcementOwnership,
        Item = ingredientItem,
        VisualHost = visualHost,
        Tool = tool,
        CarryItemId = nextCarryItemId,
        Id = id,
        ItemType = if smoothie then "Smoothie" else "Ingredient",
        Smoothie = if smoothie then SmoothieItem.Copy(smoothie) else nil,
        Root = root,
        ClearVisual = clearVisual,
        Height = itemHeight,
        ShiftDown = shiftDown,
        Releasing = false,
        Destroying = false,
        Connections = {},
    }
    table.insert(stack, reservation)
    held[player] = stack
    syncHeld(player)
    if onCommitted then
        onCommitted()
    end
    local function ownsTool(): boolean
        local current: { HeldItem } = held[player] or {}
        for _, item in current do
            if item.Tool == tool then
                return true
            end
        end
        return false
    end
    local function cleanupThisTool()
        if ownsTool() then
            InventoryService.CleanupCharacter(player)
        end
    end
    table.insert(
        reservation.Connections,
        tool.Equipped:Connect(function()
            syncHeld(player)
        end)
    )
    table.insert(
        reservation.Connections,
        tool.Unequipped:Connect(function()
            if not ownsTool() then
                return
            end
            -- Selection changes never transfer ownership or remove overhead visuals.
            syncHeld(player)
        end)
    )
    table.insert(reservation.Connections, humanoid.Died:Connect(cleanupThisTool))
    table.insert(reservation.Connections, player.CharacterRemoving:Connect(cleanupThisTool))
    table.insert(
        reservation.Connections,
        tool.Destroying:Connect(function()
            local current = held[player] or {}
            for index = #current, 1, -1 do
                local item = current[index]
                if item.Tool == tool then
                    item.Destroying = true
                    releaseHeld(player, false, nil, index)
                end
            end
        end)
    )
    tool.Parent = backpack
    -- Keep the player's next selected ingredient equipped during automatic refills.
    if promoting and selectedItem(player) then
        return true
    end
    local equipped = pcall(equipTool, player, humanoid, tool)
    if not equipped or tool.Parent ~= player.Character then
        -- Suppress automatic re-equip while removing a failed reservation.
        switching[player] = true
        local failedIndex = table.find(held[player] or {}, reservation)
        if failedIndex then
            removeAt(player, failedIndex)
        end
        switching[player] = nil
        return false
    end
    if not promoting and id and not smoothie and deps.DiscoveryService and not preparedGrants[player] then
        deps.DiscoveryService.DiscoverIngredient(player, id)
    end
    return true
end

function InventoryService.RefreshHelper(player: Player)
    local items: { Types.IngredientItem } = cargo[player] or {}
    player:SetAttribute("HelperCount", #items)
    if deps.PetService then
        deps.PetService.RefreshSpeed(player)
    end
    if displays[player] then
        displays[player]:Destroy()
        displays[player] = nil
    end
    if #items == 0 then
        return
    end
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then
        return
    end
    local host = Instance.new("Model")
    host.Name = "HelperIngredients"
    host.Parent = character
    displays[player] = host
    local height = 0
    for _, unit in items do
        local visual = deps.IngredientService.CreateVisual(unit.IngredientId, unit)
        if visual then
            local _, _, size = CarryPresentation.Attach(visual, host, root, height, true)
            height += size
        end
    end
end

-- Refill only after successful voluntary removals. Forced drops and rollback must never pull from cargo.
refill = function(player: Player)
    local items = cargo[player]
    if not items or #items == 0 then
        return
    end
    local before = #items
    while #items > 0 and InventoryService.GetCarryCount(player) < InventoryService.GetCarryCapacity(player) do
        local unit = items[1]
        local visual = deps.IngredientService.CreateVisual(unit.IngredientId, unit)
        if not visual then
            break
        end
        table.remove(items, 1)
        if not equipVisual(player, unit.IngredientId, visual, nil, nil, unit.AnnouncementOwnership, unit, true) then
            table.insert(items, 1, unit)
            break
        end
    end
    if #items ~= before then
        InventoryService.RefreshHelper(player)
    end
end

function InventoryService.GrantSmoothie(player: Player, data: Types.SmoothieData): boolean
    if
        not MovementService.CanPerformGameplayAction(player)
        or not carried[player]
        or not SmoothieItem.Valid(data)
        or InventoryService.GetCarryCount(player) >= InventoryService.GetCarryCapacity(player)
    then
        return false
    end
    local visual = SmoothieGeometry.CreateTool(data)
    return visual ~= nil and equipVisual(player, nil, visual, data)
end

-- Server-only direct reward path. Use the same item identity, geometry and held
-- stack as a world pickup, without publishing an unclaimed object to Workspace.
function InventoryService.GrantIngredient(player: Player, id: string): boolean
    if
        not MovementService.CanPerformGameplayAction(player)
        or not carried[player]
        or not deps.IngredientService.GetDefinition(id)
        or InventoryService.GetFreeIngredientSlots(player) <= 0
    then
        return false
    end
    local prepared = preparedGrants[player]
    local visual = if prepared then table.remove(prepared[id]) else deps.IngredientService.CreateVisual(id)
    if not visual then
        return false
    end
    local item = Item.New(id, game:GetService("HttpService"):GenerateGUID(false), "Unknown")
    return equipVisual(player, id, visual, nil, nil, nil, item)
end

-- Validates capacity and gameplay conditions and builds every visual before the
-- caller commits a pickup. The returned one-shot transaction never yields.
function InventoryService.PrepareIngredientReward(player: Player, ids: { string }): (() -> boolean)?
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if
        not MovementService.CanPerformGameplayAction(player)
        or not carried[player]
        or not player:FindFirstChildOfClass("Backpack")
        or not humanoid
        or humanoid.Health <= 0
        or not root
        or not root:IsA("BasePart")
        or InventoryService.GetFreeIngredientSlots(player) < #ids
        or preparedGrants[player]
    then
        return nil
    end
    local visuals: { [string]: { Instance } } = {}
    local function dispose()
        for _, list in visuals do
            for _, visual in list do
                visual:Destroy()
            end
        end
    end
    for _, id in ids do
        -- Lucky rewards require authored art. Ordinary grants retain their
        -- existing geometry behavior, including its legacy fallback path.
        local templates = game:GetService("ServerStorage"):FindFirstChild("Ingredients")
        local template = templates and templates:FindFirstChild(id)
        if
            not deps.IngredientService.GetDefinition(id)
            or not template
            or not (template:IsA("Model") or template:IsA("BasePart"))
            or not template.Archivable
            or not WorldUtil.Part(template)
        then
            dispose()
            return nil
        end
        local ok, visual = pcall(deps.IngredientService.CreateVisual, id)
        if not ok or not visual then
            dispose()
            return nil
        end
        visuals[id] = visuals[id] or {}
        table.insert(visuals[id], visual)
    end
    local used = false
    return function(): boolean
        if used then
            return false
        end
        used = true
        local equipped = selectedItem(player)
        local previous: { [HeldItem]: boolean } = {}
        local existing: { HeldItem } = held[player] or {}
        for _, record in existing do
            previous[record] = true
        end
        local storedBefore = #(cargo[player] or {})
        preparedGrants[player] = visuals
        local ok, granted = pcall(function(): boolean
            for _, id in ids do
                if not InventoryService.GrantIngredient(player, id) then
                    return false
                end
            end
            return true
        end)
        if not ok or not granted then
            local items = cargo[player] or {}
            while #items > storedBefore do
                table.remove(items)
            end
            switching[player] = true
            local stack = held[player] or {}
            for index = #stack, 1, -1 do
                if not previous[stack[index]] then
                    removeAt(player, index)
                end
            end
            switching[player] = nil
            if equipped and previous[equipped] and equipped.Tool.Parent then
                pcall(equipTool, player, humanoid :: Humanoid, equipped.Tool)
            end
        end
        preparedGrants[player] = nil
        if #(cargo[player] or {}) ~= storedBefore then
            InventoryService.RefreshHelper(player)
        end
        dispose()
        if not ok or not granted then
            return false
        end
        if deps.DiscoveryService then
            for _, id in ids do
                -- Notification failure cannot turn an already committed grant into a retry.
                local discovered, problem = pcall(deps.DiscoveryService.DiscoverIngredient, player, id)
                if not discovered then
                    warn("[LuckyBlock] Discovery notification failed: " .. tostring(problem))
                end
            end
        end
        return true
    end
end

-- Separate loose smoothie path; replicated contents never enter this transaction.
function InventoryService.CarryWorldSmoothie(player: Player, object: Instance): boolean
    if not MovementService.CanPerformGameplayAction(player) then
        return false
    end
    if not WorldUtil.Near(player, object, Economy.InteractionDistance) then
        return false
    end
    return deps.SmoothieWorldItemService.Claim(object, function(data)
        return InventoryService.GrantSmoothie(player, data)
    end)
end

local function resolveSmoothie(player: Player, requested: Instance?, allowBackpack: boolean?): HeldItem?
    if not MovementService.CanPerformGameplayAction(player) then
        return nil
    end
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then
        return nil
    end
    local selected = selectedItem(player)
    if selected and selected.Smoothie and not selected.Releasing and not selected.Destroying then
        return if not requested or requested == selected.Tool then selected else nil
    end
    if requested or not allowBackpack then
        return nil
    end
    local backpack = player:FindFirstChildOfClass("Backpack")
    local stack = held[player]
    if backpack and stack then
        for index = #stack, 1, -1 do
            local item = stack[index]
            if item.Smoothie and not item.Releasing and not item.Destroying and item.Tool.Parent == backpack then
                return item
            end
        end
    end
    return nil
end

function InventoryService.GetHeldSmoothie(
    player: Player,
    requested: Instance?,
    allowBackpack: boolean?
): Types.SmoothieData?
    local record = resolveSmoothie(player, requested, allowBackpack)
    return if record and record.Smoothie then SmoothieItem.Copy(record.Smoothie) else nil
end

function InventoryService.ConsumeHeldSmoothie(player: Player, allowBackpack: boolean?): Types.SmoothieData?
    local record = resolveSmoothie(player, nil, allowBackpack)
    if not record or not record.Smoothie then
        return nil
    end
    local data = SmoothieItem.Copy(record.Smoothie)
    removeAt(player, table.find(held[player], record))
    refill(player)
    return data
end

-- Reserve/consume privately so failed carry equips cannot unlock a discovery.
local claimWorldItem: (Player, Instance) -> boolean

function InventoryService.CarryWorldItem(player: Player, object: Instance): boolean
    if not MovementService.CanPerformGameplayAction(player) then
        return false
    end
    local record = getLoosePickupRecord(player, object)
    local backpack = player:FindFirstChildOfClass("Backpack")
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if
        InventoryService.GetFreeIngredientSlots(player) <= 0
        or not record
        or not backpack
        or not humanoid
        or humanoid.Health <= 0
        or not root
        or not root:IsA("BasePart")
    then
        return false
    end
    -- This claim-to-reservation transaction must not yield. Consume removes the server
    -- identity before another request can claim it; only the visual is cloned for carry.
    local pickupPart = WorldUtil.Part(object)
    local pickupPosition = if pickupPart then pickupPart.Position else nil
    local ownership = if deps.AnnouncementService then deps.AnnouncementService.GetOwnership(object) else nil
    local visual = object:Clone()
    if not claimWorldItem(player, object) then
        visual:Destroy()
        return false
    end
    InventoryService.RemoveUnit(player, record.Id)
    local equipped = equipVisual(player, record.Id, visual, nil, function()
        if pickupPosition then
            GameplaySfx.Emit("IngredientPickup", pickupPosition)
        end
    end, ownership, record.Item)
    if equipped and deps.AnnouncementService then
        deps.AnnouncementService.Acquired(player, ownership)
    end
    return equipped
end

local ripenessConnection: RBXScriptConnection? = nil
function InventoryService.Init(services)
    deps = services
    if persistenceConnection then
        persistenceConnection:Disconnect()
    end
    persistenceConnection = stashChanged.Event:Connect(function(owner)
        local id = deps.TycoonService.GetSessionId(owner)
        local profile = if id then stashProfiles[id] else nil
        if profile and stashes[owner] then
            StashPersistence.Stage(profile, StashRecords.Encode(stashes[owner]))
            if not profile.Scheduled then
                profile.Scheduled = true
                task.delay(6, function()
                    profile.Scheduled = false
                    if stashProfiles[id] == profile and not profile.Closing then
                        StashPersistence.Save(profile)
                    end
                end)
            end
        end
    end)
    local events = Shared.Events
    if events and not events:FindFirstChild("StashAction") then
        local remote = Instance.new("RemoteFunction")
        remote.Name = "StashAction"
        remote.OnServerInvoke = InventoryService.RequestStash
        remote.Parent = events
    end
    if ripenessConnection then
        ripenessConnection:Disconnect()
    end
    local elapsed = 0
    ripenessConnection = game:GetService("RunService").Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < 1 then
            return
        end
        elapsed = 0
        local now = workspace:GetServerTimeNow()
        for owner, slots in stashes do
            local changed = false
            for _, slot in slots do
                for _, unit in slot.Ingredients do
                    if not unit.IsRipe and Item.IsRipe(unit, now) then
                        Item.Resolve(unit, now)
                        changed = true
                    end
                end
            end
            if changed then
                stashChanged:Fire(owner)
            end
        end
    end)
end
local function refreshSlotMetadata(slot: Types.StashSlot, part: BasePart?)
    slot.Protected = part ~= nil and StashSlots.IsProtected(part, slot.SlotIndex)
    slot.Capacity = if slot.ItemType == "Smoothie" then 1 else ingredientSlotCapacity()
end
local function refreshStashMetadata(player: Player)
    local plot = deps.TycoonService.GetPlot(player)
    local fixtures = if plot then deps.TycoonService.GetFixtures(plot, "PlayerStash") else {}
    local parts = if plot
            and #fixtures == 1
            and deps.TycoonService.GetOwner(fixtures[1]) == player
        then StashSlots.Resolve(fixtures[1], StashSlots.Expansion(plot))
        else {}
    local slots: { [number]: Types.StashSlot } = stashes[player] or {}
    for index, slot in slots do
        refreshSlotMetadata(slot, parts[index])
    end
end
local function ensureStash(player: Player)
    if stashes[player] then
        refreshStashMetadata(player)
        return
    end
    stashes[player] = {}
    for index = 1, Upgrades.SecondStorage[2].Value do
        stashes[player][index] = {
            SlotIndex = index,
            Ingredients = {},
            Count = 0,
            Capacity = ingredientSlotCapacity(),
            Protected = false,
        }
    end
    refreshStashMetadata(player)
end
function InventoryService.AddPlayer(player: Player)
    if carried[player] then
        return
    end
    player:SetAttribute("RipenessTutorialShown", false)
    carried[player] = {}
    syncHeld(player)
    ensureStash(player)
    stashChanged:Fire(player)
end
-- Membership publication runs before departing-player cleanup. Transfer the same
-- authoritative stash, including withdrawals, to the promoted session owner.
function InventoryService.BindPlayer(player: Player)
    local id = deps.TycoonService.GetSessionId(player)
    local previous = if id then starterSessions[id] else nil
    if not id or not previous or previous == player or deps.TycoonService.GetSessionOwner(id) ~= player then
        return
    end
    stashes[player], stashes[previous] = stashes[previous], nil
    starterSessions[id] = player
    stashChanged:Fire(player)
end
function InventoryService.GetStackCap(player: Player): number
    return Upgrades.StackSize[deps.PlayerDataService.GetUpgrade(player, "StackSize")].Value
end
function InventoryService.GetStashLayout(player: Player)
    refreshStashMetadata(player)
    local tier = if deps.TycoonService.GetUpgrade then deps.TycoonService.GetUpgrade(player, "SecondStorage") else 1
    local protected = 0
    local slots: { [number]: Types.StashSlot } = stashes[player] or {}
    for index, slot in slots do
        if index <= Upgrades.SecondStorage[tier].Value and slot.Protected then
            protected += 1
        end
    end
    return { Slots = Upgrades.SecondStorage[tier].Value, Protected = protected }
end
function InventoryService.GetHeldIngredientId(player: Player, newestFirst: boolean?): string?
    local record = resolveActionItem(player, nil, newestFirst)
    return if record and record.ItemType == "Ingredient" and not record.Releasing then record.Id else nil
end
function InventoryService.HasCarriedIngredient(player: Player): boolean
    local stack: { HeldItem } = held[player] or {}
    for _, record in stack do
        if
            record.ItemType == "Ingredient"
            and not record.Releasing
            and not record.Destroying
            and record.Tool.Parent
        then
            return true
        end
    end
    return false
end
function InventoryService.GetCarriedIngredientIds(player: Player): { string }
    local ids: { string } = {}
    local stack: { HeldItem } = held[player] or {}
    for _, record in stack do
        if
            record.ItemType == "Ingredient"
            and not record.Releasing
            and not record.Destroying
            and record.Tool.Parent
        then
            table.insert(ids, record.Id :: string)
        end
    end
    return ids
end
-- Copies of owned cups, including stored cups, for server guidance reconciliation.
function InventoryService.GetSmoothieInventory(player: Player): { any }
    local result = {}
    local stack: { HeldItem } = held[player] or {}
    for _, record in stack do
        if record.Smoothie and not record.Releasing and not record.Destroying and record.Tool.Parent then
            table.insert(result, { Data = SmoothieItem.Copy(record.Smoothie) })
        end
    end
    local plot = deps.TycoonService.GetPlot(player)
    local owner = if plot then deps.TycoonService.GetOwner(plot) else nil
    local stash: { [number]: Types.StashSlot } = (if owner then stashes[owner] else nil) or {}
    for index, slot in stash do
        if slot.Smoothie then
            table.insert(result, { Data = SmoothieItem.Copy(slot.Smoothie), Slot = index })
        end
    end
    return result
end
-- Guide-only query. In-flight throws never count as accepted blender ingredients.
function InventoryService.HasIngredientInFlight(player: Player): boolean
    local pending = thrownIngredients[player]
    if not pending then
        return false
    end
    for index = #pending, 1, -1 do
        local entry = pending[index]
        local part = WorldUtil.Part(entry.Object)
        local settled = os.clock() >= entry.ObserveAfter and (not part or part.AssemblyLinearVelocity.Magnitude < 1)
        if
            entry.SessionId ~= deps.TycoonService.GetSessionId(player)
            or settled
            or not deps.IngredientService.GetRecord(entry.Object)
        then
            table.remove(pending, index)
        end
    end
    return #pending > 0
end
-- Compatibility API: load once per progression, not once per plot claim.
function InventoryService.InitializeTutorialStash(player: Player): (boolean, string?)
    local id = deps.TycoonService.GetSessionId(player)
    if not id or deps.TycoonService.GetSessionOwner(id) ~= player then
        return false, "NotSessionOwner"
    end
    if starterSessions[id] then
        return true
    end
    if restoring[player] then
        return false, "StashLoading"
    end
    ensureStash(player)
    local original = stashes[player]
    -- Do not replace legitimate live contents, even if initialization was called late.
    for _, slot in original do
        if slot.Count ~= 0 or #slot.Ingredients > 0 or slot.Smoothie then
            return false, "StashAlreadyPopulated"
        end
    end
    restoring[player] = true
    local claimProfile = require(game:GetService("ReplicatedStorage").Shared.ClaimProfile)
    claimProfile.Mark("stash.persistence.begin")
    local profile, reason = StashPersistence.Open(player.UserId, function()
        local prepared = StashRecords.Decode({})
        for _, group in StarterStash do
            assert(#group.Ingredients <= ingredientSlotCapacity(), "StarterSlotCapacity")
            local slot = prepared[group.Slot]
            for _, ingredientId in group.Ingredients do
                local definition = deps.IngredientService.GetDefinition(ingredientId)
                assert(
                    definition and table.find(definition.Tags, group.Tag),
                    "InvalidStarterIngredient " .. ingredientId
                )
                table.insert(
                    slot.Ingredients,
                    Item.New(ingredientId, game:GetService("HttpService"):GenerateGUID(false), "Unknown")
                )
            end
        end
        return StashRecords.Encode(prepared)
    end)
    claimProfile.Mark("stash.persistence.end", { Success = profile ~= nil })
    restoring[player] = nil
    if not profile then
        return false, reason
    end
    -- DataStore yields. Only the exact still-live session may receive the restore.
    if deps.TycoonService.GetSessionId(player) ~= id or stashes[player] ~= original then
        StashPersistence.Close(profile)
        return false, "StaleStashRestore"
    end
    local ok, restored = pcall(StashRecords.Decode, profile.Slots)
    if not ok then
        StashPersistence.Close(profile)
        return false, tostring(restored)
    end
    stashes[player] = restored
    starterSessions[id], stashProfiles[id] = player, profile
    refreshStashMetadata(player)
    stashChanged:Fire(player)
    return true
end
-- Server-only consumption of the same selected/fallback carry record as throw.
-- Remove the reservation before destroying its Tool so reentrant actions cannot
-- consume it twice. Attributes and caller-provided ingredient IDs grant no rights.
function InventoryService.ConsumeHeldIngredient(player: Player, expectedId: string, newestFirst: boolean?): string?
    local record = resolveActionItem(player, nil, newestFirst)
    local backpack = player:FindFirstChildOfClass("Backpack")
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    if
        not MovementService.CanPerformGameplayAction(player)
        or not humanoid
        or humanoid.Health <= 0
        or not record
        or record.ItemType ~= "Ingredient"
        or record.Id ~= expectedId
        or not record.Tool.Parent
        or (record.Tool.Parent ~= player.Character and record.Tool.Parent ~= backpack)
        or not record.Root.Parent
    then
        return nil
    end
    record.Releasing = true
    removeAt(player, table.find(held[player], record))
    refill(player)
    return record.Id
end
-- Deadlines are evaluated on demand; no delayed callback can reach a recycled plot.
function InventoryService.GetStashRaidState(owner: Player)
    local sessionId = deps.TycoonService.GetSessionId(owner)
    local raid = if sessionId then raids[sessionId] else nil
    local now = workspace:GetServerTimeNow()
    return {
        SessionId = sessionId,
        State = if not raid or now >= raid.ProtectionEndsAt
            then "Normal"
            elseif now < raid.RaidEndsAt then "RaidActive"
            else "Protected",
        RaidEndsAt = if raid then raid.RaidEndsAt else 0,
        ProtectionEndsAt = if raid then raid.ProtectionEndsAt else 0,
    }
end
function InventoryService.CleanupSession(sessionId: string)
    local owner = starterSessions[sessionId]
    local profile = stashProfiles[sessionId]
    stashProfiles[sessionId] = nil
    starterSessions[sessionId] = nil
    if profile then
        if owner and stashes[owner] then
            StashPersistence.Stage(profile, StashRecords.Encode(stashes[owner]))
        end
        StashPersistence.Close(profile)
    end
    if owner then
        stashes[owner] = nil
        ensureStash(owner)
        stashChanged:Fire(owner)
    end
    for player, pending in thrownIngredients do
        for index = #pending, 1, -1 do
            if pending[index].SessionId == sessionId then
                table.remove(pending, index)
            end
        end
        if #pending == 0 then
            thrownIngredients[player] = nil
        end
    end
    raids[sessionId] = nil
end
function InventoryService.GetSnapshot(player: Player)
    local layout = InventoryService.GetStashLayout(player)
    local stash = {}
    local promoted = false
    local now = workspace:GetServerTimeNow()
    local source = stashes[player]
    if source then
        for index, stack in source do
            if index > layout.Slots then
                continue
            end
            for _, item in stack.Ingredients do
                if not item.IsRipe and Item.IsRipe(item, now) then
                    Item.Resolve(item, now)
                    promoted = true
                end
            end
            stash[index] = table.clone(stack)
            stash[index].Value = StashValue.Calculate(stack)
            stash[index].Ingredients = {}
            for _, item in stack.Ingredients do
                Item.Resolve(item, workspace:GetServerTimeNow())
                local copy = table.clone(item)
                copy.AnnouncementOwnership = nil
                table.insert(stash[index].Ingredients, copy)
            end
            if stack.Smoothie then
                stash[index].Smoothie = SmoothieItem.Copy(stack.Smoothie)
            end
        end
    end
    if promoted then
        stashChanged:Fire(player)
    end
    local counts = {}
    local reservations: { [string]: { Types.IngredientItem } } = carried[player] or {}
    for id, units in reservations do
        counts[id] = #units
    end
    return {
        Carried = counts,
        Stash = stash,
        Layout = InventoryService.GetStashLayout(player),
    }
end
local function reserveUnit(player: Player, id: string, item: Types.IngredientItem?): boolean
    if not carried[player] or not deps.IngredientService.GetDefinition(id) then
        return false
    end
    local units = carried[player][id] or {}
    local count = #units
    if count >= InventoryService.GetStackCap(player) then
        return false
    end
    table.insert(units, item or Item.New(id, game:GetService("HttpService"):GenerateGUID(false), "Unknown"))
    carried[player][id] = units
    return true
end
function InventoryService.AddUnit(player: Player, id: string): boolean
    if not reserveUnit(player, id) then
        return false
    end
    if deps.DiscoveryService then
        deps.DiscoveryService.DiscoverIngredient(player, id)
    end
    return true
end
function InventoryService.RemoveUnit(player: Player, id: string): (boolean, Types.IngredientItem?)
    local units = carried[player] and carried[player][id]
    if not units or #units == 0 then
        return false, nil
    end
    local unit = table.remove(units)
    if #units == 0 then
        carried[player][id] = nil
    end
    return true, unit
end
claimWorldItem = function(player: Player, object: Instance): boolean
    if not MovementService.CanPerformGameplayAction(player) then
        return false
    end
    local record = getLoosePickupRecord(player, object)
    if not record then
        return false
    end
    if not reserveUnit(player, record.Id, record.Item) then
        return false
    end
    if not deps.IngredientService.Consume(object, true) then
        InventoryService.RemoveUnit(player, record.Id)
        return false
    end
    return true
end
function InventoryService.ClaimWorldItem(player: Player, object: Instance): boolean
    local record = getLoosePickupRecord(player, object)
    if not record or not claimWorldItem(player, object) then
        return false
    end
    if deps.DiscoveryService then
        deps.DiscoveryService.DiscoverIngredient(player, record.Id)
    end
    return true
end
-- Materialize ONE reserved unit. Caller cannot supply a spawn position or contents.
function InventoryService.ReleaseUnit(player: Player, id: string): Instance?
    if not MovementService.CanPerformGameplayAction(player) then
        return nil
    end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    local now = os.clock()
    if
        not root
        or not root:IsA("BasePart")
        or not humanoid
        or humanoid.Health <= 0
        or now < (releaseAt[player] or 0)
    then
        return nil
    end
    local removed, unit = InventoryService.RemoveUnit(player, id)
    if not removed then
        return nil
    end
    releaseAt[player] = now + 0.25
    local object = deps.IngredientService.Spawn(id, root.CFrame * CFrame.new(0, 2, -3), player, nil, { Item = unit })
    if not object then
        reserveUnit(player, id, unit)
    end
    local part = WorldUtil.Part(object)
    if part then
        part.AssemblyLinearVelocity = root.CFrame.LookVector * 25 + Vector3.new(0, 18, 0)
    end
    return object
end
function InventoryService.DropOne(player: Player): Instance?
    if topItem(player) then
        return InventoryService.DropHeld(player)
    end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root or not root:IsA("BasePart") then
        return nil
    end
    local id = next(carried[player] or {})
    if not id then
        return nil
    end
    local _, unit = InventoryService.RemoveUnit(player, id)
    local object = deps.IngredientService.Spawn(id, root.CFrame * CFrame.new(0, 1, -3), nil, nil, { Item = unit })
    if not object then
        reserveUnit(player, id, unit)
    end
    return object
end
-- Resolve the unique server-tagged fixture and actual slot, never a client position.
local function getSlotPart(owner: Player, index: number): BasePart?
    if
        type(index) ~= "number"
        or index ~= index
        or index % 1 ~= 0
        or index < 1
        or index > InventoryService.GetStashLayout(owner).Slots
    then
        return nil
    end
    local plot = deps.TycoonService.GetPlot(owner)
    if not plot then
        return nil
    end
    local fixtures = deps.TycoonService.GetFixtures(plot, "PlayerStash")
    if #fixtures ~= 1 or deps.TycoonService.GetOwner(fixtures[1]) ~= owner then
        return nil
    end
    local expansion = StashSlots.Expansion(plot)
    if index > StashConfig.Slots and (not expansion or expansion:GetAttribute("StashExpansionReady") ~= true) then
        return nil
    end
    local part = StashSlots.Resolve(fixtures[1], expansion)[index]
    local slot = stashes[owner] and stashes[owner][index]
    if slot then
        refreshSlotMetadata(slot, part)
    end
    return part
end
local function accessible(player: Player, owner: Player, index: number): boolean
    if not writable(owner) or not MovementService.CanPerformGameplayAction(player) then
        return false
    end
    local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    return humanoid ~= nil
        and humanoid.Health > 0
        and WorldUtil.Near(player, getSlotPart(owner, index), Economy.InteractionDistance)
end
local function friendly(player: Player, owner: Player): boolean
    local plot = deps.TycoonService.GetPlot(owner)
    return plot ~= nil and deps.TycoonService.GetOwner(plot) == owner and deps.TycoonService.GetPlot(player) == plot
end
function InventoryService.CanWithdraw(player: Player, owner: Player, index: number): boolean
    local slot = stashes[owner] and stashes[owner][index]
    if not writable(owner) or not slot or not getSlotPart(owner, index) or not deps.TycoonService.GetPlot(player) then
        return false
    end
    if friendly(player, owner) then
        return true
    end
    if deps.ProtectionService and deps.ProtectionService.IsProtected(owner) then
        return false
    end
    local plot = deps.TycoonService.GetPlot(owner)
    if plot and deps.LockBaseService and deps.LockBaseService.IsLocked(plot) then
        return false
    end
    return not slot.Protected and InventoryService.GetStashRaidState(owner).State ~= "Protected"
end
local function heldKey(record: HeldItem): string?
    return if record.Smoothie then record.Smoothie.BlendId else record.Id
end
local function clearSlot(slot: Types.StashSlot)
    slot.ItemType, slot.IngredientId, slot.Smoothie = nil, nil, nil
    slot.Ingredients = {}
    slot.Count, slot.Capacity = 0, ingredientSlotCapacity()
end
-- Server-only NPC theft. Caller holds the plot transaction and claims
-- its one theft attempt before entering. Never transfers the unit to another inventory.
function InventoryService.RemoveThiefIngredient(
    owner: Player,
    sessionId: string,
    committed: ((Types.IngredientItem) -> ())?
): Types.IngredientItem?
    local plot = deps.TycoonService.GetPlot(owner)
    if
        not writable(owner)
        or not plot
        or deps.TycoonService.GetOwner(plot) ~= owner
        or deps.TycoonService.GetSessionId(owner) ~= sessionId
        or InventoryService.GetStashRaidState(owner).State == "Protected"
    then
        return nil
    end
    local candidates: { { Slot: Types.StashSlot, UnitIndex: number } } = {}
    refreshStashMetadata(owner)
    local slots: { [number]: Types.StashSlot } = stashes[owner] or {}
    for index, slot in slots do
        if not slot.Protected and slot.ItemType == "Ingredient" and getSlotPart(owner, index) then
            for unitIndex in slot.Ingredients do
                table.insert(candidates, { Slot = slot, UnitIndex = unitIndex })
            end
        end
    end
    if #candidates == 0 then
        return nil
    end
    local chosen = candidates[math.random(1, #candidates)]
    local slot = chosen.Slot
    -- No yield or presentation event between selection and removal: this is commit.
    local unit = assert(table.remove(slot.Ingredients, chosen.UnitIndex))
    Item.ExitStash(unit, workspace:GetServerTimeNow())
    slot.Count = #slot.Ingredients
    if slot.Count == 0 then
        clearSlot(slot)
    else
        slot.IngredientId = slot.Ingredients[1].IngredientId
    end
    -- Transfer the exact unit before Immediate stash listeners can reject/destroy
    -- the thief. This callback must not yield or publish presentation.
    if committed then
        committed(unit)
    end
    stashChanged:Fire(owner)
    return unit
end

-- The caller relinquishes its exclusive thief reservation before publishing.
-- This uses the same registry, pickup and cleanup path as ordinary held drops.
function InventoryService.ReleaseThiefIngredient(item: Types.IngredientItem, at: CFrame): Instance?
    local object = deps.IngredientService.Spawn(item.IngredientId, at, nil, true, { Item = item })
    if object and deps.AnnouncementService then
        deps.AnnouncementService.TrackWorld(object, item.AnnouncementOwnership)
    end
    return object
end
local function depositSelected(player: Player, itemType: string, key: string, index: number, owner: Player): boolean
    local record = resolveActionItem(player)
    if
        not record
        or record.Releasing
        or record.Destroying
        or record.ItemType ~= itemType
        or heldKey(record) ~= key
        or not friendly(player, owner)
        or not accessible(player, owner, index)
    then
        return false
    end
    local slot = stashes[owner] and stashes[owner][index]
    if not slot then
        return false
    end
    if record.ItemType == "Smoothie" then
        if slot.Count ~= 0 or not record.Smoothie then
            return false
        end
        slot.IngredientId = nil
        slot.Smoothie = SmoothieItem.Copy(record.Smoothie)
        slot.Count, slot.Capacity = 1, 1
    else
        local capacity = ingredientSlotCapacity()
        if slot.Count >= capacity or (slot.Count > 0 and slot.ItemType ~= "Ingredient") then
            return false
        end
        slot.Smoothie = nil
        local unit = assert(record.Item)
        unit.AnnouncementOwnership = record.AnnouncementOwnership
        Item.EnterStash(unit, workspace:GetServerTimeNow())
        table.insert(slot.Ingredients, unit)
        slot.IngredientId = record.Id
        slot.Count += 1
        slot.Capacity = capacity
    end
    slot.ItemType = record.ItemType
    if record.ItemType == "Ingredient" and player:GetAttribute("RipenessTutorialShown") ~= true then
        player:SetAttribute("RipenessTutorialShown", true)
    end
    removeAt(player, table.find(held[player], record))
    refill(player)
    stashChanged:Fire(owner)
    return true
end
-- Preserve the legacy ingredient-only signature; id is a match assertion.
function InventoryService.Deposit(player: Player, id: string, index: number): boolean
    local plot = deps.TycoonService.GetPlot(player)
    local owner = if plot then deps.TycoonService.GetOwner(plot) else nil
    return owner ~= nil and depositSelected(player, "Ingredient", id, index, owner)
end
function InventoryService.Withdraw(player: Player, index: number, stashOwner: Player?): boolean
    local owner = stashOwner or player
    if not InventoryService.CanWithdraw(player, owner, index) or not accessible(player, owner, index) then
        return false
    end
    local slot = stashes[owner][index]
    if not hasRoom(player, slot.ItemType == "Smoothie") then
        return false
    end
    local now = workspace:GetServerTimeNow()
    local unitIndex = 1
    for i, candidate in slot.Ingredients do
        Item.Resolve(candidate, now)
        if
            Item.GetStoredRipenessSeconds(candidate, now)
            > Item.GetStoredRipenessSeconds(slot.Ingredients[unitIndex], now)
        then
            unitIndex = i
        end
    end
    local unit = slot.Ingredients[unitIndex]
    local id = if unit then unit.IngredientId else slot.IngredientId
    local smoothie = if slot.Smoothie then SmoothieItem.Copy(slot.Smoothie) else nil
    if slot.Count < 1 or (not id and not smoothie) then
        return false
    end
    local visual = if smoothie
        then SmoothieGeometry.CreateTool(smoothie)
        else deps.IngredientService.CreateVisual(id, unit)
    if not visual then
        return false
    end
    -- Recheck after visual creation and immediately before the slot reservation.
    -- A rejected TAKE leaves the exact stored units and held inventory untouched.
    if not InventoryService.CanWithdraw(player, owner, index) then
        visual:Destroy()
        return false
    end
    -- Synchronous reservation; restore the exact record list on failed equip.
    local ownership = if unit then unit.AnnouncementOwnership else nil
    local previous = table.clone(slot)
    slot.Ingredients = table.clone(slot.Ingredients)
    if not smoothie then
        table.remove(slot.Ingredients, unitIndex)
    end
    slot.Count -= 1
    if slot.Count == 0 then
        clearSlot(slot)
    else
        slot.IngredientId = slot.Ingredients[#slot.Ingredients].IngredientId
    end
    local taken = if unit then table.clone(unit) else nil
    if taken then
        Item.ExitStash(taken, now)
        if not friendly(player, owner) then
            taken.WasStolen = true
        end
    end
    if not equipVisual(player, id, visual, smoothie, nil, ownership, taken) then
        stashes[owner][index] = previous
        return false
    end
    if deps.AnnouncementService then
        deps.AnnouncementService.Acquired(player, ownership)
    end
    if not friendly(player, owner) then
        if deps.TasksService then
            deps.TasksService.RecordSteal(player)
        end
        deps.PlayerDataService.IncrementStat(player, "IngredientsStolen")
        local state = InventoryService.GetStashRaidState(owner)
        if state.SessionId and state.State == "Normal" then
            local raidEnd = workspace:GetServerTimeNow() + StashConfig.RaidWindowSeconds
            raids[state.SessionId] = {
                RaidEndsAt = raidEnd,
                ProtectionEndsAt = raidEnd + StashConfig.RaidProtectionSeconds,
            }
        end
    end
    if not smoothie and friendly(player, owner) and deps.TutorialService then
        deps.TutorialService.Mark(player, "TookStashItem")
    end
    if not friendly(player, owner) and deps.ProtectionService and deps.ProtectionService.IsProtected(player) then
        deps.ProtectionService.Forfeit(player)
    end
    stashChanged:Fire(owner)
    return true
end
function InventoryService.Steal(player: Player, owner: Player, index: number): boolean
    return not friendly(player, owner) and InventoryService.Withdraw(player, index, owner)
end
-- Both directions use the existing item ledger and synchronous transfer paths.
function InventoryService.InteractStash(
    player: Player,
    index: number,
    owner: Player?,
    fixture: Instance?,
    action: any
): (boolean, string?)
    if action ~= "STORE" and action ~= "TAKE" then
        return false, "INVALID ACTION!"
    end
    local part = if owner then getSlotPart(owner, index) else nil
    if
        not owner
        or not part
        or not deps.TycoonService.GetSessionId(player)
        or (fixture and part ~= fixture and not part:IsDescendantOf(fixture))
        or not accessible(player, owner, index)
    then
        return false, "UNAVAILABLE!"
    end
    local slot = stashes[owner] and stashes[owner][index]
    if not slot then
        return false, "UNAVAILABLE!"
    end
    if
        (action == "STORE" and not friendly(player, owner))
        or (action == "TAKE" and not InventoryService.CanWithdraw(player, owner, index))
    then
        return false, "PROTECTED!"
    end
    if stashBusy[player] or stashBusy[owner] then
        return false, "PLEASE WAIT!"
    end
    local selected = resolveActionItem(player)
    if action == "STORE" then
        if not selected or not heldKey(selected) then
            return false, "NOTHING TO STORE!"
        end
        if
            slot.Count >= slot.Capacity
            or (slot.Count > 0 and (selected.ItemType == "Smoothie" or slot.ItemType == "Smoothie"))
        then
            return false, "SLOT FULL!"
        end
    else
        if slot.Count == 0 then
            return false, "SLOT EMPTY!"
        end
        if not hasRoom(player, slot.ItemType == "Smoothie") then
            return false, "CARRY FULL!"
        end
    end
    -- Lock actor and target sessions against reentrant transfers and membership changes.
    local transactions = {}
    if deps.TycoonService.BeginTransaction then
        local actors: { Player } = if deps.TycoonService.GetSessionId(player)
                == deps.TycoonService.GetSessionId(owner)
            then { player }
            else { player, owner }
        for _, actor in actors do
            local token = deps.TycoonService.BeginTransaction(actor, deps.TycoonService.GetRequestContext(actor))
            if not token then
                for _, previous in transactions do
                    deps.TycoonService.EndTransaction(previous)
                end
                return false, "PLEASE WAIT!"
            end
            table.insert(transactions, token)
        end
    end
    stashBusy[player], stashBusy[owner] = true, true
    local ok, success = pcall(function()
        if action == "STORE" then
            return depositSelected(player, assert(selected).ItemType, assert(heldKey(assert(selected))), index, owner)
        end
        return InventoryService.Withdraw(player, index, owner)
    end)
    stashBusy[player], stashBusy[owner] = nil, nil
    for _, token in transactions do
        deps.TycoonService.EndTransaction(token)
    end
    if not ok then
        warn("Stash transfer failed: " .. tostring(success))
    end
    return ok and success == true, if ok and success then nil else "UNAVAILABLE!"
end

-- Network requests identify only an authored prompt, explicit action and session revision.
function InventoryService.RequestStash(player: Player, prompt: any, action: any, context: any): (boolean, string?)
    if
        type(context) ~= "table"
        or not deps.TycoonService.ValidateActor(player, context)
        or (action ~= "STORE" and action ~= "TAKE")
        or typeof(prompt) ~= "Instance"
        or not prompt:IsA("ProximityPrompt")
        or not prompt.Enabled
        or not prompt:IsDescendantOf(workspace)
        or prompt.Name ~= "StashPrompt"
        or prompt:GetAttribute("PlayerStashPrompt") ~= true
    then
        return false, "UNAVAILABLE!"
    end
    local part = prompt.Parent
    local owner = if part then deps.TycoonService.GetOwner(part) else nil
    local index = if part then part:GetAttribute("StashLogicalSlotIndex") else nil
    if
        not owner
        or not part
        or part:FindFirstChild("StashPrompt") ~= prompt
        or type(index) ~= "number"
        or getSlotPart(owner, index) ~= part
        or context.TargetSessionId ~= deps.TycoonService.GetSessionId(owner)
    then
        return false, "UNAVAILABLE!"
    end
    local id = context.RequestId
    if type(id) ~= "number" or id ~= id or id % 1 ~= 0 or id < 1 or id > 2 ^ 53 then
        return false, "UNAVAILABLE!"
    end
    local previous = stashRequests[player]
    if previous and id <= previous.Id then
        return false, "PLEASE WAIT!"
    end
    local now = workspace:GetServerTimeNow()
    stashRequests[player] = { Id = id, NextAt = now + 0.06 }
    if previous and now < previous.NextAt then
        return false, "PLEASE WAIT!"
    end
    return InventoryService.InteractStash(player, index, owner, part, action)
end
function InventoryService.RemovePlayer(player: Player)
    cargo[player] = nil
    if displays[player] then
        displays[player]:Destroy()
        displays[player] = nil
    end
    thrownIngredients[player] = nil
    stashRequests[player] = nil
    InventoryService.DropHeld(player)
    InventoryService.ClearHeld(player)
    carried[player] = nil
    stashes[player] = nil
    stashChanged:Fire(player)
    releaseAt[player] = nil
end
return require(script.Parent.StudioServices).Wrap("InventoryService", InventoryService)
