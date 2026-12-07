-- Refill and producer provenance through the real server spawn boundaries.
local owner = player(2)
local follower = player(2)
local spawned = {}
local spawnService = table.clone(ingredients)
spawnService.Spawn = function(...)
    local object = ingredients.Spawn(...)
    table.insert(spawned, object)
    return object
end
local market = loadModule("MarketService")
market.Init({ IngredientService = spawnService, InventoryService = inventory })
local function marker(id)
    local object = part("Stock", workspaceFake)
    object:SetAttribute("IngredientId", id)
    object:SetAttribute("RespawnSeconds", 9876) -- Retired ordinary marker override.
    return object
end
local function displays(markerPart)
    local left, right
    for _, child in markerPart:GetChildren() do
        if child.Name == "IngredientSpawnDisplay" then
            if child.Position.X < 0 then
                left = child
            else
                right = child
            end
        end
    end
    setup(left and right, "separate stock display positions")
    return left, right
end
local cadences = { { "Blueberry", 3 }, { "Pear", 12 }, { "Crab", 40 }, { "Melon", 90 }, { "Gummy_Bear", 300 } }
for _, sample in cadences do
    local pedestal = marker(sample[1])
    local before = #spawned
    market.Register(pedestal)
    market.Step()
    local first, second = spawned[before + 1], spawned[before + 2]
    local left, right = displays(pedestal)
    check(#spawned == before + 2, "market stocks two pickups immediately")
    check(ingredients.GetRecord(first).Item.Origin == "Market", "market stock opts into premium provenance")
    setup(market.Claim(owner, pedestal), "first market claim")
    local firstDeadline = now + sample[2]
    check(left:GetAttribute("RespawnAt") == firstDeadline, "first market slot publishes its refill deadline")
    check(left:GetAttribute("RespawnDuration") == sample[2], "market publishes the full radial fill duration")
    check(
        right:GetAttribute("RespawnAt") == nil and pedestal:GetAttribute("StockIngredientId") == sample[1],
        "taking one market pickup leaves the other in stock"
    )
    now += 1
    setup(inventory.CarryWorldItem(follower, second), "follower takes remaining market pickup")
    check(not market.Claim(owner, pedestal), "market cannot grant a third pickup")
    local secondDeadline = now + sample[2]
    check(right:GetAttribute("RespawnAt") == secondDeadline, "second market slot starts its own cooldown")
    inventory.ClearHeld(owner)
    inventory.ClearHeld(follower)
    now = firstDeadline - 0.01
    market.Step()
    check(pedestal:GetAttribute("StockIngredientId") == nil, "market cannot refill early")
    now = firstDeadline
    market.Step()
    check(
        #spawned == before + 3
            and left:GetAttribute("RespawnAt") == nil
            and right:GetAttribute("RespawnAt") == secondDeadline,
        "first slot refills while second is cooling down"
    )
    now = secondDeadline
    market.Step()
    check(#spawned == before + 4 and right:GetAttribute("RespawnAt") == nil, "second slot refills on its own deadline")
    market.Unregister(pedestal)
end
local drop = market.SpawnDrop(frame(), "Melon")
check(ingredients.GetRecord(drop).Item.Origin == "Market", "market world output provenance")
drop:Destroy()
-- The actual ordinary world markers use a component-owned lifecycle, separate from MarketService.
local attachments, timers = {}, {}
local world = table.clone(cache.WorldUtil)
world.BindTag = function(tag, callback)
    attachments[tag] = callback
end
local chunk = assert(loadstring(sources.IngredientSpawnComponent))
setfenv(
    chunk,
    setmetatable({
        script = { Parent = { Parent = { Services = parent } } },
        require = function(name)
            return if name == "WorldUtil" then world else loadModule(name)
        end,
        task = {
            delay = function(seconds, callback)
                local timer = { Seconds = seconds, Run = callback }
                table.insert(timers, timer)
                return timer
            end,
            cancel = function(timer)
                timer.Cancelled = true
            end,
        },
    }, { __index = env })
)
local component = chunk()
component.Init({ IngredientService = spawnService })
for _, sample in cadences do
    local station = marker(sample[1])
    local before = #spawned
    local cleanup = attachments.IngredientSpawn(station)
    local first, second = spawned[before + 1], spawned[before + 2]
    local left, right = displays(station)
    check(#spawned == before + 2, "ordinary marker stocks two pickups immediately")
    check(first:GetPivot().Position.X < second:GetPivot().Position.X, "ordinary pickups have distinct positions")
    check(ingredients.GetRecord(first).Item.Origin == "Market", "ordinary marker creates Market unit")
    setup(inventory.CarryWorldItem(owner, first), "first world pickup")
    local firstTimer = timers[#timers]
    local firstDeadline = now + sample[2]
    check(firstTimer.Seconds == sample[2], "live world marker uses shared refill and secret exemption")
    check(
        left:GetAttribute("RespawnAt") == firstDeadline and right:GetAttribute("RespawnAt") == nil,
        "taking one world pickup starts only its own cooldown"
    )
    now += 1
    check(not inventory.CarryWorldItem(follower, first), "consumed pickup cannot be claimed again")
    setup(inventory.CarryWorldItem(follower, second), "follower takes remaining world pickup")
    local secondTimer = timers[#timers]
    local secondDeadline = now + sample[2]
    check(right:GetAttribute("RespawnAt") == secondDeadline, "second world slot publishes its own deadline")
    inventory.ClearHeld(owner)
    inventory.ClearHeld(follower)
    now = firstDeadline
    firstTimer.Run()
    check(
        #spawned == before + 3
            and left:GetAttribute("RespawnAt") == nil
            and right:GetAttribute("RespawnAt") == secondDeadline,
        "first world refill neither restocks nor resets the second slot"
    )
    now = secondDeadline
    secondTimer.Run()
    check(#spawned == before + 4 and right:GetAttribute("RespawnAt") == nil, "second world slot refills independently")
    cleanup()
end
local announces = 0
component.Bind({ IngredientService = spawnService }, "AnnouncedIngredientSpawn", function()
    announces += 1
end)
local station = marker("Dragon_Fruit")
station:SetAttribute("MinRespawnSeconds", 240)
station:SetAttribute("MaxRespawnSeconds", 360)
local before = #spawned
local cleanup = attachments.AnnouncedIngredientSpawn(station)
local firstEvent, secondEvent = spawned[before + 1], spawned[before + 2]
check(
    #spawned == before + 2 and ingredients.GetRecord(firstEvent).Item.Origin == "Event" and announces == 1,
    "both Event pickups stock with a single station announcement"
)
firstEvent:Destroy()
local firstEventTimer = timers[#timers]
check(firstEventTimer.Seconds >= 240 and firstEventTimer.Seconds <= 360, "announced cadence retains authored range")
local firstEventDisplay = displays(station)
check(
    firstEventDisplay:GetAttribute("RespawnDuration") == firstEventTimer.Seconds,
    "radial uses the sampled event cooldown"
)
firstEventTimer.Run()
check(announces == 1 and #spawned == before + 3, "restocking a partially stocked station stays quiet")
spawned[#spawned]:Destroy()
local pendingEventTimer = timers[#timers]
secondEvent:Destroy()
timers[#timers].Run()
check(announces == 2, "announced station publishes when it becomes available again")
cleanup()
check(pendingEventTimer.Cancelled, "removing a station cancels its empty slot's timer")
local output = loadModule("MuncherOutput")
output.Placement = function()
    return frame(), vec(0, 0, 0)
end
local transaction = { Model = instance("Model"), At = frame(), Reward = "Melon" }
setup(output.Spawn(ingredients, transaction), "muncher output spawns")
check(
    ingredients.GetRecord(transaction.Output).Item.Origin == "Muncher",
    "real muncher producer records non-premium provenance"
)
print("PASS: economy supply and producer provenance")
