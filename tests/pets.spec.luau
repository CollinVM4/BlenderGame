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
    local transfer = { Count = player:GetAttribute("HelperCount"), ItemId = player:GetAttribute("HelperPassId") }
    local payload = if action == "Buy" then context else transfer
    return remote.OnServerInvoke(player, action, tier, ctx or payload)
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
check(not pickup("Banana") and player:GetAttribute("HelperCount") == 0, "fourth pickup never auto-transfers")
check(
    request("Pass", 1, { Count = 0, ItemId = -1 }) ~= "" and toolCount() == 3,
    "stale selection cannot move a different item"
)
check(
    request("Pass", 1) == "" and toolCount() == 2 and player:GetAttribute("HelperTop") == "Strawberry",
    "selected ingredient leaves hotbar"
)
check(request("Pass", 1) == "" and request("Pass", 1) == "" and toolCount() == 0, "all cargo stays outside backpack")
check(
    not inventory.ThrowHeld(player) and not inventory.HasCarriedIngredient(player),
    "cargo cannot be thrown or used directly"
)
local create = ingredients.CreateVisual
ingredients.CreateVisual = function()
    return nil
end
check(request("Take", 1) ~= "" and player:GetAttribute("HelperCount") == 3, "failed take retains cargo")
ingredients.CreateVisual = create
check(
    request("Take", 1) == "" and player:GetAttribute("HeldIngredientId") == "Banana" and toolCount() == 1,
    "take restores newest first"
)
check(request("Take", 1) == "" and request("Take", 1) == "" and toolCount() == 3, "take restores exactly three")
inventory.ClearHeld(player)
local speed = movement.GetBaseWalkSpeed(player)
for tier = 2, 4 do
    check(
        request("Buy", tier - 1) == ""
            and inventory.GetCarryCapacity(player) == 3
            and player:GetAttribute("PetSlots") == tier + 2,
        "only helper gains a slot"
    )
    for i = 1, tier + 2 do
        setup(pickup("Banana") and request("Pass", tier) == "", "fill helper")
    end
    check(
        toolCount() == 0 and movement.GetBaseWalkSpeed(player) == speed * (if tier == 2 then 1.05 else 1.1),
        "full helper speed"
    )
    setup(pickup("Banana") and pickup("Cherries") and pickup("Strawberry"), "fill hands separately")
    check(request("Take", tier) ~= "" and request("Pass", tier) ~= "" and toolCount() == 3, "both capacities enforced")
    check(request("Unequip", tier) ~= "" and player:GetAttribute("HelperCount") == tier + 2, "unequip protects cargo")
    inventory.ClearHeld(player)
    for i = 1, tier + 2 do
        setup(request("Take", tier) == "", "unload")
        inventory.ClearHeld(player)
    end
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
