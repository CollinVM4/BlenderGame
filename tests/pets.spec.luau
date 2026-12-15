workspaceFake.Gravity = 196.2
local saved = {}
services.Players.PlayerRemoving = signal()
services.DataStoreService = {
    GetDataStore = function()
        return {
            GetAsync = function(_, key)
                return saved[key]
            end,
            UpdateAsync = function(_, key, fn)
                saved[key] = fn(saved[key])
            end,
        }
    end,
}
env.game.BindToClose = function() end
player.UserId = 123
local pass = loadModule("Pets")
pass.PassId = 88
local owns = false
services.MarketplaceService = {
    PromptGamePassPurchaseFinished = signal(),
    UserOwnsGamePassAsync = function(_, userId, id)
        return owns and userId == 123 and id == 88
    end,
}
local pets = loadModule("PetService")
local movement = loadModule("MovementService")
local deps = {
    IngredientService = ingredients,
    InventoryService = inventory,
    PlayerDataService = data,
    TycoonService = sessionTestAuthority,
    MovementService = movement,
    PetService = pets,
}
inventory.Init(deps)
movement.Init(deps)
pets.Init(deps)
pets.AddPlayer(player)
flush()
local remote
for _, obj in allInstances do
    if obj.Name == "ManagePet" then
        remote = obj
    end
end
local context = sessionTestAuthority.GetRequestContext(player)
local function request(action, tier, ctx)
    now += 1
    return remote.OnServerInvoke(player, action, tier, ctx or context)
end
check(request("Buy", 0) == "Need more cash" and inventory.GetCarryCapacity(player) == 3, "no free unlock")
data.SetCash(player, 200000)
check(request("Buy", 0, {}) ~= "" and data.GetCash(player) == 200000, "stale plot rejected")
check(
    request("Buy", 0) == "" and data.GetCash(player) == 197500 and player:GetAttribute("PetSlots") == 3,
    "first adoption"
)
check(request("Buy", 0) ~= "" and data.GetCash(player) == 197500, "replay rejected")
check(
    not buyTestUpgrade(data, player, "CarryCapacity", 2) and data.GetCash(player) == 197500,
    "retired carry upgrades never charge"
)
local function toolCount()
    local total = 0
    for _, container in { backpack, character } do
        for _, obj in container:GetChildren() do
            if obj:IsA("Tool") then
                total += 1
            end
        end
    end
    return total
end
local function pickup(id)
    return inventory.CarryWorldItem(player, ingredients.Spawn(id, translate(), nil, true))
end
setup(pickup("Banana") and pickup("Cherries") and pickup("Strawberry"), "fill hands")
check(
    pickup("Tire") and pickup("Cherries") and toolCount() == 3 and player:GetAttribute("HelperCount") == 2,
    "overflow has no tools"
)
check(request("Pass", 1) ~= "" and request("Take", 1) ~= "", "old manual commands rejected")
check(
    inventory.ThrowHeld(player) ~= nil
        and table.concat(inventory.GetCarriedIngredientIds(player), ",") == "Banana,Cherries,Tire",
    "oldest pickup fills thrown slot"
)
check(player:GetAttribute("HelperCount") == 1 and toolCount() == 3, "one refill")
local plot = sessionTestAuthority.GetPlot(player)
local stash = instance("Model")
stash.Name, stash.Parent = "PlayerStash", plot
services.CollectionService:AddTag(stash, "PlayerStash")
part("Slot1", stash, vec(2, 2, 2), root.CFrame):SetAttribute("SlotIndex", 1)
check(inventory.Deposit(player, inventory.GetHeldIngredientId(player), 1), "store selected ingredient")
check(toolCount() == 3 and player:GetAttribute("HelperCount") == 0, "store refills slot")
check(
    inventory.Withdraw(player, 1) and toolCount() == 3 and player:GetAttribute("HelperCount") == 1,
    "withdraw overflow"
)
local spawn = ingredients.Spawn
ingredients.Spawn = function()
    return nil
end
check(
    not inventory.ThrowHeld(player) and player:GetAttribute("HelperCount") == 1 and toolCount() == 3,
    "failed throw keeps both stacks"
)
ingredients.Spawn = spawn
local create = ingredients.CreateVisual
local calls = 0
ingredients.CreateVisual = function(...)
    calls += 1
    if calls == 1 then
        return create(...)
    end
    return nil
end
check(
    inventory.ThrowHeld(player) ~= nil and player:GetAttribute("HelperCount") == 1 and toolCount() == 2,
    "failed promotion retains cargo"
)
ingredients.CreateVisual = create
check(
    inventory.ThrowHeld(player) ~= nil and player:GetAttribute("HelperCount") == 0 and toolCount() == 2,
    "retry on next throw"
)
inventory.ClearHeld(player)
local templates = instance("Folder")
templates.Name, templates.Parent = "Ingredients", storage
part("Banana", templates, vec(1, 1, 1), translate())
setup(pickup("Banana") and pickup("Cherries"), "two slots used before pack")
local award = inventory.PrepareIngredientReward(player, { "Banana", "Banana", "Banana" })
check(
    award and award() and toolCount() == 3 and player:GetAttribute("HelperCount") == 2,
    "reward spans both inventories"
)
check(not inventory.PrepareIngredientReward(player, { "Banana", "Banana" }), "partial pack cannot fit")
check(inventory.DropCarriedIngredients(player, "BatStun") == 5, "reward drops once")
local speed = movement.GetBaseWalkSpeed(player)
for tier = 2, 4 do
    check(
        request("Buy", tier - 1) == ""
            and inventory.GetCarryCapacity(player) == 3
            and player:GetAttribute("PetSlots") == tier + 2,
        "only helper gains a slot"
    )
    for i = 1, tier + 5 do
        setup(pickup("Banana"), "fill hands and helper")
    end
    check(
        toolCount() == 3
            and player:GetAttribute("HelperCount") == tier + 2
            and movement.GetBaseWalkSpeed(player) == speed * (if tier == 2 then 1.05 else 1.1),
        "full helper speed"
    )
    local extra = ingredients.Spawn("Tire", translate(), nil, true)
    check(
        not inventory.CarryWorldItem(player, extra) and ingredients.GetRecord(extra),
        "full capacity leaves pickup in world"
    )
    check(request("Unequip", tier) ~= "", "occupied helper stays equipped")
    check(inventory.DropCarriedIngredients(player, "BatStun", vec(1, 0, 0)) == tier + 5, "hit drops both stacks")
    check(
        toolCount() == 0
            and player:GetAttribute("HelperCount") == 0
            and inventory.DropCarriedIngredients(player, "BatStun") == 0,
        "hit never refills or duplicates"
    )
    check(movement.GetBaseWalkSpeed(player) == speed * (if tier == 4 then 1.1 else 1), "empty speed")
end
check(request("Buy", 4) ~= "" and data.GetCash(player) == 37500, "max tier cannot spend again")
check(
    request("Unequip", 4) == ""
        and inventory.GetCarryCapacity(player) == 3
        and movement.GetBaseWalkSpeed(player) == speed,
    "unequip"
)
check(request("Equip", 4) == "" and player:GetAttribute("PetSlots") == 6, "equip")
flush()
services.Players.PlayerRemoving:Fire(player)
pets.AddPlayer(player)
flush()
check(player:GetAttribute("PetTier") == 4 and player:GetAttribute("PetSlots") == 6, "rejoin restores max tier")

services.Players.PlayerRemoving:Fire(player)
table.clear(saved)
pets.AddPlayer(player)
flush()
local finished = services.MarketplaceService.PromptGamePassPurchaseFinished
finished:Fire(player, 88, true)
check(player:GetAttribute("PetTier") == 0, "unverified pass refused")
owns = true
finished:Fire(player, 89, true)
check(player:GetAttribute("PetTier") == 0, "other passes ignored")
finished:Fire(player, 88, true)
check(
    player:GetAttribute("PetTier") == 1 and data.GetCash(player) == 37500,
    "verified pass grants base pet without charging cash"
)
