--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Constants.Economy)
local SpawnDisplay = require(script.Parent.IngredientSpawnDisplay)
local WorldUtil = require(script.Parent.WorldUtil)
local MarketService = {}
local CollectionService = game:GetService("CollectionService")
local deps: any
type Stock = {
    Item: Instance?,
    RespawnAt: number,
    Id: string,
    Seconds: number,
    Display: Attachment,
    Destroying: RBXScriptConnection?,
}
local pedestals: { [BasePart]: Stock } = {}

local function disconnectStock(state: Stock)
    if state.Destroying then
        state.Destroying:Disconnect()
        state.Destroying = nil
    end
end

local function startRefill(pedestal: BasePart, state: Stock, now: number)
    disconnectStock(state)
    state.Item = nil
    pedestal:SetAttribute("StockIngredientId", nil)
    state.RespawnAt = now + state.Seconds
    state.Display:SetAttribute("RespawnAt", state.RespawnAt)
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
        if typeof(id) ~= "string" or not deps.IngredientService.GetDefinition(id) then
            warn("[MarketService] Set an explicit valid IngredientId: " .. pedestal:GetFullName())
            return
        end
        local definition = deps.IngredientService.GetDefinition(id)
        local seconds = Economy.SpecialRefillSeconds[id] or Economy.RefillSeconds[definition.JumpLocation]
        local display = SpawnDisplay.Create(pedestal, definition.Rarity, Vector3.new(0, pedestal.Size.Y / 2 + 1, 0))
        pedestals[pedestal] = { Item = nil, RespawnAt = 0, Id = id, Seconds = seconds :: number, Display = display }
    end
end
function MarketService.Unregister(pedestal: BasePart)
    local state = pedestals[pedestal]
    pedestals[pedestal] = nil
    pedestal:SetAttribute("StockIngredientId", nil)
    if state then
        disconnectStock(state)
        state.Display:Destroy()
        if state.Item then
            state.Item:Destroy()
        end
    end
end
function MarketService.Step()
    local now = workspace:GetServerTimeNow()
    for pedestal, state in pedestals do
        if state.Item and not deps.IngredientService.GetRecord(state.Item) then
            -- Retire stock moved out of Workspace before allowing a replacement.
            local retired = state.Item
            startRefill(pedestal, state, now)
            retired:Destroy()
        end
        if pedestal:IsDescendantOf(workspace) and not state.Item and now >= state.RespawnAt then
            local id = state.Id
            state.Item = deps.IngredientService.Spawn(
                id,
                pedestal.CFrame * CFrame.new(0, pedestal.Size.Y / 2 + 1, 0),
                nil,
                true,
                { Origin = "Market" }
            )
            local item = state.Item
            if item then
                state.Destroying = item.Destroying:Connect(function()
                    if state.Item == item then
                        startRefill(pedestal, state, workspace:GetServerTimeNow())
                    end
                end)
                state.Display:SetAttribute("RespawnAt", nil)
                pedestal:SetAttribute("StockIngredientId", id)
            else
                startRefill(pedestal, state, now)
            end
        end
    end
end
function MarketService.Claim(player: Player, pedestal: BasePart): boolean
    local state = pedestals[pedestal]
    if not state or not state.Item or not WorldUtil.Near(player, pedestal, Economy.InteractionDistance) then
        return false
    end
    if not deps.InventoryService.CarryWorldItem(player, state.Item) then
        return false
    end
    if state.Item then
        startRefill(pedestal, state, workspace:GetServerTimeNow())
    end
    return true
end
-- Server-only drop boundary for future ant defeat handlers.
function MarketService.SpawnDrop(at: CFrame, id: string): Instance?
    return deps.IngredientService.Spawn(id, at, nil, nil, { Origin = "Market" })
end
return require(script.Parent.StudioServices).Wrap("MarketService", MarketService)
