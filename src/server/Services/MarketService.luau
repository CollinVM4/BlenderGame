--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Constants.Economy)
local SpawnDisplay = require(script.Parent.IngredientSpawnDisplay)
local WorldUtil = require(script.Parent.WorldUtil)
local MarketService = {}
local CollectionService = game:GetService("CollectionService")
local deps: any

type Slot = {
    Item: Instance?,
    RespawnAt: number,
    Offset: Vector3,
    Display: Attachment,
    Destroying: RBXScriptConnection?,
}
type Stock = { Id: string, Seconds: number, Slots: { Slot } }
local pedestals: { [BasePart]: Stock } = {}

local function disconnectStock(slot: Slot)
    if slot.Destroying then
        slot.Destroying:Disconnect()
        slot.Destroying = nil
    end
end

local function startRefill(pedestal: BasePart, state: Stock, slot: Slot, now: number)
    disconnectStock(slot)
    slot.Item = nil
    slot.RespawnAt = now + state.Seconds
    slot.Display:SetAttribute("RespawnAt", slot.RespawnAt)
    for _, other in state.Slots do
        if other.Item then
            return
        end
    end
    pedestal:SetAttribute("StockIngredientId", nil)
end

function MarketService.Init(services)
    deps = services
end

function MarketService.Register(pedestal: BasePart)
    if
        CollectionService:HasTag(pedestal, "IngredientSpawn")
        or CollectionService:HasTag(pedestal, "AnnouncedIngredientSpawn")
    then
        warn("[MarketService] Use only one spawn tag: " .. pedestal:GetFullName())
        return
    end
    if not pedestals[pedestal] then
        local id = pedestal:GetAttribute("IngredientId")
        local definition = if typeof(id) == "string" then deps.IngredientService.GetDefinition(id) else nil
        if typeof(id) ~= "string" or not definition then
            warn("[MarketService] Set an explicit valid IngredientId: " .. pedestal:GetFullName())
            return
        end
        local seconds = Economy.SpecialRefillSeconds[id] or Economy.RefillSeconds[definition.JumpLocation]
        local slots: { Slot } = {}
        for index = 1, Economy.WorldSpawnSlots do
            local offset = SpawnDisplay.GetSlotOffset(pedestal, index, Economy.WorldSpawnSlots)
            local display = SpawnDisplay.Create(
                pedestal,
                definition.Rarity,
                Vector3.new(offset.X, pedestal.Size.Y / 2 + 1, offset.Z)
            )
            table.insert(slots, { Item = nil, RespawnAt = 0, Offset = offset, Display = display })
        end
        pedestals[pedestal] = { Id = id, Seconds = seconds :: number, Slots = slots }
    end
end

function MarketService.Unregister(pedestal: BasePart)
    local state = pedestals[pedestal]
    pedestals[pedestal] = nil
    pedestal:SetAttribute("StockIngredientId", nil)
    if state then
        for _, slot in state.Slots do
            disconnectStock(slot)
            slot.Display:Destroy()
            if slot.Item then
                slot.Item:Destroy()
            end
        end
    end
end

local function stepSlot(pedestal: BasePart, state: Stock, slot: Slot, now: number)
    if slot.Item and not deps.IngredientService.GetRecord(slot.Item) then
        -- Retire stock moved out of Workspace before allowing a replacement.
        local retired = slot.Item
        startRefill(pedestal, state, slot, now)
        retired:Destroy()
    end
    if slot.Item or now < slot.RespawnAt then
        return
    end
    local offset = slot.Offset
    local item = deps.IngredientService.Spawn(
        state.Id,
        pedestal.CFrame * CFrame.new(offset.X, pedestal.Size.Y / 2 + 1, offset.Z),
        nil,
        true,
        { Origin = "Market" }
    )
    if not item then
        startRefill(pedestal, state, slot, now)
        return
    end
    slot.Item = item
    slot.Destroying = item.Destroying:Connect(function()
        if slot.Item == item then
            startRefill(pedestal, state, slot, workspace:GetServerTimeNow())
        end
    end)
    slot.Display:SetAttribute("RespawnAt", nil)
    pedestal:SetAttribute("StockIngredientId", state.Id)
end

function MarketService.Step()
    local now = workspace:GetServerTimeNow()
    for pedestal, state in pedestals do
        if pedestal:IsDescendantOf(workspace) then
            for _, slot in state.Slots do
                stepSlot(pedestal, state, slot, now)
            end
        end
    end
end

function MarketService.Claim(player: Player, pedestal: BasePart): boolean
    local state = pedestals[pedestal]
    if not state or not WorldUtil.Near(player, pedestal, Economy.InteractionDistance) then
        return false
    end
    for _, slot in state.Slots do
        local item = slot.Item
        if item and deps.InventoryService.CarryWorldItem(player, item) then
            if slot.Item == item then
                startRefill(pedestal, state, slot, workspace:GetServerTimeNow())
            end
            return true
        end
    end
    return false
end

-- Server-only drop boundary for future ant defeat handlers.
function MarketService.SpawnDrop(at: CFrame, id: string): Instance?
    return deps.IngredientService.Spawn(id, at, nil, nil, { Origin = "Market" })
end

return require(script.Parent.StudioServices).Wrap("MarketService", MarketService)
