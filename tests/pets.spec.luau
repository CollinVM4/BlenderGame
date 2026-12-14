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
    request("Buy", 0) == "" and data.GetCash(player) == 197500 and inventory.GetCarryCapacity(player) == 6,
    "first adoption"
)
check(request("Buy", 0) ~= "" and data.GetCash(player) == 197500, "replay does not upgrade")
local speed = movement.GetBaseWalkSpeed(player)
for tier = 2, 4 do
    check(request("Buy", tier - 1) == "" and inventory.GetCarryCapacity(player) == 5 + tier, "one slot per tier")
    for i = 1, 5 + tier do
        setup(inventory.CarryWorldItem(player, ingredients.Spawn("Banana", translate(), nil, true)), "fill slots")
    end
    check(not inventory.CarryWorldItem(player, ingredients.Spawn("Banana", translate(), nil, true)), "enforce cap")
    check(request("Rest", tier) ~= "" and inventory.GetCarryCount(player) == 5 + tier, "occupied slots protected")
    check(movement.GetBaseWalkSpeed(player) == speed * (if tier == 2 then 1.05 else 1.1), "full speed")
    inventory.ClearHeld(player)
    check(movement.GetBaseWalkSpeed(player) == speed * (if tier == 4 then 1.1 else 1), "empty speed")
end
check(request("Buy", 4) ~= "" and data.GetCash(player) == 37500, "max tier cannot spend again")
check(
    request("Rest", 4) == "" and inventory.GetCarryCapacity(player) == 3 and movement.GetBaseWalkSpeed(player) == speed,
    "rest"
)
check(request("Equip", 4) == "" and inventory.GetCarryCapacity(player) == 9, "equip")
flush()
services.Players.PlayerRemoving:Fire(player)
pets.AddPlayer(player)
flush()
check(player:GetAttribute("PetTier") == 4 and inventory.GetCarryCapacity(player) == 9, "rejoin restores max tier")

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
