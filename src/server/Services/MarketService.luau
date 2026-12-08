--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Constants.Economy)
local Reserve = require(script.Parent.IngredientRefillReserve)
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
    Reserve: Reserve.State,
    Destroying: RBXScriptConnection?,
}
local pedestals: { [BasePart]: Stock } = {}

local function disconnectStock(state: Stock)
    if state.Destroying then
        state.Destroying:Disconnect()
        state.Destroying = nil
    end
end

local spawnStock: (BasePart, Stock, number) -> ()

local function startRefill(pedestal: BasePart, state: Stock, now: number)
    disconnectStock(state)
    state.Item = nil
    pedestal:SetAttribute("StockIngredientId", nil)
    local waitFor = Reserve.Spend(state.Reserve, now, state.Seconds)
    if waitFor then
        state.RespawnAt = SpawnDisplay.StartCooldown(state.Display, waitFor.StartedAt, waitFor.Duration)
    else
        state.RespawnAt = now
        task.defer(function()
            if pedestals[pedestal] == state then
                spawnStock(pedestal, state, workspace:GetServerTimeNow())
            end
        end)
    end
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
        local display = SpawnDisplay.Create(pedestal)
        pedestals[pedestal] = {
            Item = nil,
            RespawnAt = 0,
            Id = id,
            Seconds = seconds :: number,
            Display = display,
            Reserve = Reserve.New(definition.Rarity, seconds),
        }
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
spawnStock = function(pedestal: BasePart, state: Stock, now: number)
    if state.Item or now < state.RespawnAt or not pedestal:IsDescendantOf(workspace) then
        return
    end

    local item = deps.IngredientService.Spawn(
        state.Id,
        pedestal.CFrame * CFrame.new(0, pedestal.Size.Y / 2 + 1, 0),
        nil,
        true,
        { Origin = "Market" }
    )
    if not item then
        state.RespawnAt = SpawnDisplay.StartCooldown(state.Display, now, state.Seconds)
        return
    end

    state.Item = item
    state.Destroying = item.Destroying:Connect(function()
        if state.Item == item then
            startRefill(pedestal, state, workspace:GetServerTimeNow())
        end
    end)
    state.Display:SetAttribute("RespawnAt", nil)
    pedestal:SetAttribute("StockIngredientId", state.Id)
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
        spawnStock(pedestal, state, now)
    end
end
function MarketService.Claim(player: Player, pedestal: BasePart): boolean
    local state = pedestals[pedestal]
    if not state or not state.Item or not WorldUtil.Near(player, pedestal, Economy.InteractionDistance) then
        return false
    end
    local item = state.Item
    if not deps.InventoryService.CarryWorldItem(player, item) then
        return false
    end
    if state.Item == item then
        startRefill(pedestal, state, workspace:GetServerTimeNow())
    end
    return true
end
-- Server-only drop boundary for future ant defeat handlers.
function MarketService.SpawnDrop(at: CFrame, id: string): Instance?
    return deps.IngredientService.Spawn(id, at, nil, nil, { Origin = "Market" })
end
return require(script.Parent.StudioServices).Wrap("MarketService", MarketService)
