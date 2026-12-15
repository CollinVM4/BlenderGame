local authoredIngredients = instance("Folder")
authoredIngredients.Name, authoredIngredients.Parent = "Ingredients", storage
for _, id in { "Apple", "Banana", "Melon", "Crab" } do
    part(id, authoredIngredients)
end
-- Actual inventory grants, including an injected failure after a successful unit.
local p, humanoid = player(1)
for _ = 1, inventory.GetCarryCapacity(p) do
    setup(inventory.GrantIngredient(p, "Apple"), "fill normal carry")
end
local capacity = inventory.GetCarryCapacity(p)
check(not inventory.GrantIngredient(p, "Apple"), "ordinary direct grant rejects full carry")
check(not inventory.PrepareIngredientReward(p, { "Apple", "Banana", "Apple" }), "full hands leave reward unclaimed")
check(not inventory.PrepareIngredientReward(p, { "Melon" }), "single rewards respect cap")
check(inventory.GetCarryCount(p) == capacity, "rejected rewards change nothing")
inventory.ClearHeld(p)
check(not inventory.PrepareIngredientReward(p, { "Steak" }), "Lucky never relies on generated fallback art")
local before = inventory.GetCarryCount(p)
local realGrant = inventory.GrantIngredient
local grants = 0
inventory.GrantIngredient = function(...)
    grants += 1
    if grants == 2 then
        return false
    end
    return realGrant(...)
end
local rollback = inventory.PrepareIngredientReward(p, { "Apple", "Banana", "Apple" })
check(rollback and not rollback(), "injected second grant failure rejects batch")
check(inventory.GetCarryCount(p) == before and not rollback(), "rollback leaves no partial award and cannot replay")
inventory.GrantIngredient = realGrant
local visual = ingredients.CreateVisual
ingredients.CreateVisual = function(id)
    return if id == "Banana" then nil else visual(id)
end
check(not inventory.PrepareIngredientReward(p, { "Apple", "Banana" }), "all visuals validated before commit")
check(inventory.GetCarryCount(p) == before, "preparation failure awards nothing")
ingredients.CreateVisual = visual
local award = inventory.PrepareIngredientReward(p, { "Apple", "Banana", "Apple" })
check(award and award() and inventory.GetCarryCount(p) == 3, "pack fits empty hands")
local tool = p.Character:FindFirstChildOfClass("Tool")
local selected = tool:GetAttribute("CarryItemId")
check(inventory.ThrowHeld(p, selected) ~= nil, "equipped ingredient can be thrown")
check(inventory.GetCarryCount(p) == 2, "throw consumes one item")
for _, container in { p.Character, p:FindFirstChildOfClass("Backpack") } do
    for _, candidate in container:GetChildren() do
        if candidate:IsA("Tool") and candidate:GetAttribute("IngredientId") == "Apple" then
            humanoid:EquipTool(candidate)
            break
        end
    end
end
check(inventory.Deposit(p, "Apple", 1), "store accepts reward")
check(inventory.GrantIngredient(p, "Apple"), "free slots usable after store")
local stash = inventory.GetSnapshot(p)
check(stash.Stash[1].Ingredients[1].Origin == "Unknown", "Lucky ingredient retains Unknown provenance")
print("PASS: Lucky capacity and rollback")

local serving, serverHumanoid = player(1)
setup(inventory.GrantSmoothie(serving, smoothie("overfill-serve")), "carry cup before prize")
local cupTool = serving.Character:FindFirstChildOfClass("Tool")
local pack = inventory.PrepareIngredientReward(serving, { "Apple", "Apple", "Apple" })
check(not pack, "pack waits until cup is served")
serverHumanoid:EquipTool(cupTool)
check(inventory.ConsumeHeldSmoothie(serving) ~= nil, "player can serve equipped cup")
