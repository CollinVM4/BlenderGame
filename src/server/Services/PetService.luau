--!strict
local Players = game:GetService("Players")
local Storage = game:GetService("ReplicatedStorage")
local Market = game:GetService("MarketplaceService")
local Pets = require(Storage.Shared.Constants.Pets)
local studio = game:GetService("RunService"):IsStudio()
local store = if studio then nil else game:GetService("DataStoreService"):GetDataStore("StorageMuncher_v1")
local Service = {}
local deps: any
type State = { tier: number, active: boolean, ready: boolean, last: number }
local states: { [Player]: State } = {}
local writing = 0

-- Only tiers persist. Concurrent saves may promote ownership but never downgrade it.
local function save(player: Player, tier: number)
    if not store then
        return
    end
    local db = store
    writing += 1
    task.spawn(function()
        for attempt = 1, 5 do
            local ok = pcall(function()
                db:UpdateAsync(tostring(player.UserId), function(old)
                    return math.max(old or 0, tier)
                end)
            end)
            if ok then
                writing -= 1
                return
            end
            task.wait(attempt)
        end
        writing -= 1
        warn("Storage Muncher save failed", player.UserId, tier)
        player:SetAttribute("PetSaveFailed", true)
    end)
end

function Service.RefreshSpeed(player: Player)
    local state = states[player]
    if not state then
        return
    end
    local bonus = Pets.Bonus(
        if state.active then state.tier else 0,
        tonumber(player:GetAttribute("CarryCount")) or 0,
        tonumber(player:GetAttribute("CarryCapacity")) or 3
    )
    if player:GetAttribute("PetSpeed") ~= bonus then
        player:SetAttribute("PetSpeed", bonus)
        deps.MovementService.RefreshPlayer(player)
    end
end

local function publish(player: Player, state: State)
    player:SetAttribute("PetTier", state.tier)
    player:SetAttribute("PetSlots", if state.active then Pets.Tiers[state.tier].Slots else 0)
    deps.InventoryService.RefreshCarry(player)
end

local function checkPass(player: Player, state: State)
    if Pets.PassId <= 0 or state.tier > 0 then
        return
    end
    local ok, owns = pcall(function()
        return Market:UserOwnsGamePassAsync(player.UserId, Pets.PassId)
    end)
    if states[player] ~= state or state.tier > 0 then
        return
    end
    if ok and owns then
        state.tier, state.active = 1, true
        publish(player, state)
    end
    player:SetAttribute("PetPassChecked", ok)
end

function Service.AddPlayer(player: Player)
    local state: State = { tier = 0, active = false, ready = false, last = -1 }
    states[player] = state
    player:GetAttributeChangedSignal("CarryCapacity"):Connect(function()
        if states[player] == state then
            deps.InventoryService.RefreshCarry(player)
        end
    end)
    player:SetAttribute("PetServes", 0)
    player:SetAttribute("PetTier", 0)
    player:SetAttribute("PetSlots", 0)
    task.spawn(function()
        local db = store
        if db then
            local loaded = false
            for attempt = 1, 3 do
                local ok, value = pcall(function()
                    return db:GetAsync(tostring(player.UserId))
                end)
                if states[player] ~= state then
                    return
                end
                if ok and (value == nil or (type(value) == "number" and Pets.Tiers[value])) then
                    state.tier = value or 0
                    loaded = true
                    break
                end
                task.wait(attempt)
            end
            if not loaded then
                player:SetAttribute("PetLoadFailed", true)
                return
            end
        end
        state.active = state.tier > 0
        publish(player, state)
        checkPass(player, state)
        if states[player] ~= state then
            return
        end
        state.ready = true
        player:SetAttribute("PetReady", true)
    end)
end

local function request(player: Player, action: string, expected: number, context: any): string
    local state = states[player]
    if not state or not state.ready or expected ~= state.tier or os.clock() - state.last < 0.35 then
        return "Try again"
    end
    state.last = os.clock()
    if action == "Buy" then
        local nextTier = state.tier + 1
        local row = Pets.Tiers[nextTier]
        if not row then
            return "Max tier"
        end
        local ok, reason = deps.TycoonService.PurchasePersonalUpgrade(player, context, row.Cost, function()
            state.tier, state.active = nextTier, true
        end)
        if not ok then
            return if reason == "InsufficientCash" then "Need more cash" else "Check your plot"
        end
        save(player, nextTier)
    elseif action == "Rest" and state.active then
        if
            not Pets.CanRest(
                deps.InventoryService.GetCarryCount(player),
                tonumber(player:GetAttribute("CarryCapacity")) or 3
            )
        then
            return "Empty the extra slots first"
        end
        state.active = false
    elseif action == "Equip" and state.tier > 0 then
        state.active = true
    else
        return "Unavailable"
    end
    publish(player, state)
    return ""
end

function Service.Init(services: any)
    deps = services
    local remote = Instance.new("RemoteFunction")
    remote.Name = "ManagePet"
    remote.OnServerInvoke = request
    remote.Parent = Storage
    Players.PlayerRemoving:Connect(function(player)
        states[player] = nil
    end)
    if Pets.PassId > 0 then
        Market.PromptGamePassPurchaseFinished:Connect(function(player, id, bought)
            local state = states[player]
            if id == Pets.PassId and bought and state and state.ready then
                checkPass(player, state)
            end
        end)
    end
    if store then
        game:BindToClose(function()
            while writing > 0 do
                task.wait(0.1)
            end
        end)
    end
end
return Service
