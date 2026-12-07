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
    object.CFrame = frame(2, 1, 0)
    object.CFrame.RightVector = vec(0, 1, 0)
    object.CFrame.UpVector = vec(-1, 0, 0)
    object:SetAttribute("IngredientId", id)
    object:SetAttribute("RespawnSeconds", 9876) -- Retired ordinary marker override.
    return object
end
local function checkPlacement(item, pedestal, height)
    local pivot = item:GetPivot()
    local expected = pedestal.CFrame * frame(0, pedestal.Size.Y / 2 + height, 0)
    check(
        (pivot.Position - expected.Position).Magnitude < 0.001
            and (pivot.UpVector - expected.UpVector).Magnitude < 0.001
            and (pivot.LookVector - expected.LookVector).Magnitude < 0.001,
        "pickup uses the original rotated spawn transform"
    )
end
local cadences = { { "Rainbow_Trout", 3 }, { "Pear", 12 }, { "Crab", 40 }, { "Melon", 90 }, { "Gummy_Bear", 300 } }
for _, sample in cadences do
    local pedestal = marker(sample[1])
    local before = #spawned
    market.Register(pedestal)
    market.Step()
    local first = spawned[before + 1]
    local display = pedestal:FindFirstChild("IngredientSpawnDisplay")
    check(#spawned == before + 1, "market publishes just one world pickup initially")
    check(ingredients.GetRecord(first).Item.Origin == "Market", "market stock opts into premium provenance")
    checkPlacement(first, pedestal, 1)
    setup(market.Claim(owner, pedestal), "first market claim")
    local firstDeadline = now + sample[2]
    check(first.Destroyed and #spawned == before + 1, "market retires the pickup before spawning the reserve")
    flush()
    local second = spawned[before + 2]
    checkPlacement(second, pedestal, 1)
    check(display:GetAttribute("RespawnAt") == nil, "reserve refill keeps the countdown hidden")
    now += 1
    setup(inventory.CarryWorldItem(follower, second), "follower takes the market refill")
    check(not market.Claim(owner, pedestal), "market cannot grant a third immediate pickup")
    check(
        display:GetAttribute("RespawnAt") == firstDeadline and display:GetAttribute("RespawnDuration") == sample[2],
        "empty market waits only for the earliest charge"
    )
    inventory.ClearHeld(owner)
    inventory.ClearHeld(follower)
    now = firstDeadline - 0.01
    market.Step()
    check(pedestal:GetAttribute("StockIngredientId") == nil and #spawned == before + 2, "market cannot refill early")
    now = firstDeadline
    market.Step()
    check(#spawned == before + 3 and display:GetAttribute("RespawnAt") == nil, "first charge respawns one pickup")
    setup(market.Claim(owner, pedestal), "take the first recharged pickup")
    check(display:GetAttribute("RespawnAt") == firstDeadline + 1, "second charge continues recharging in parallel")
    now += 1
    market.Step()
    check(#spawned == before + 4 and display:GetAttribute("RespawnAt") == nil, "second charge refills independently")
    inventory.ClearHeld(owner)
    market.Unregister(pedestal)
end
local drop = market.SpawnDrop(frame(), "Melon")
check(ingredients.GetRecord(drop).Item.Origin == "Market", "market world output provenance")
drop:Destroy()
-- The actual ordinary world markers use a component-owned lifecycle, separate from MarketService.
local attachments, timers = {}, {}
local random = 0
local mockMath = setmetatable({
    random = function()
        return random
    end,
}, { __index = math })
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
        math = mockMath,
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
for _, sample in { { "Blueberry", 3 }, { "Chili_Pepper", 12 } } do
    local station = marker(sample[1])
    local before = #spawned
    local cleanup = attachments.IngredientSpawn(station)
    setup(inventory.CarryWorldItem(owner, spawned[before + 1]), "take fast common world pickup")
    local timer = timers[#timers]
    local deadline = now + sample[2]
    local display = station:FindFirstChild("IngredientSpawnDisplay")
    check(
        #spawned == before + 1 and timer.Seconds == sample[2] and display:GetAttribute("RespawnAt") == deadline,
        "fast common world pickup starts a full countdown on its first removal"
    )
    now = deadline
    timer.Run()
    check(
        #spawned == before + 2 and display:GetAttribute("RespawnAt") == nil,
        "common pickup restocks after its full cooldown"
    )
    inventory.ClearHeld(owner)
    cleanup()

    local pedestal = marker(sample[1])
    before = #spawned
    market.Register(pedestal)
    market.Step()
    setup(market.Claim(owner, pedestal), "take fast common market pickup")
    flush()
    display = pedestal:FindFirstChild("IngredientSpawnDisplay")
    deadline = now + sample[2]
    check(
        #spawned == before + 1 and display:GetAttribute("RespawnAt") == deadline,
        "fast common market pickup starts a full countdown on its first removal"
    )
    now = deadline - 0.01
    market.Step()
    check(#spawned == before + 1, "common market pickup stays empty before the deadline")
    now = deadline
    market.Step()
    check(
        #spawned == before + 2 and display:GetAttribute("RespawnAt") == nil,
        "common market pickup restocks at the deadline"
    )
    inventory.ClearHeld(owner)
    market.Unregister(pedestal)
end

for _, sample in cadences do
    local station = marker(sample[1])
    local before = #spawned
    local cleanup = attachments.IngredientSpawn(station)
    local first = spawned[before + 1]
    local display = station:FindFirstChild("IngredientSpawnDisplay")
    check(#spawned == before + 1, "world marker publishes one initial pickup")
    checkPlacement(first, station, 3)
    check(ingredients.GetRecord(first).Item.Origin == "Market", "ordinary marker creates Market unit")
    setup(inventory.CarryWorldItem(owner, first), "first world pickup")
    local firstDeadline = now + sample[2]
    check(
        first.Destroyed and #spawned == before + 1 and timers[#timers].Seconds == 0,
        "world reserve is deferred until the old pickup is gone"
    )
    timers[#timers].Run()
    local second = spawned[before + 2]
    checkPlacement(second, station, 3)
    check(display:GetAttribute("RespawnAt") == nil, "world countdown stays hidden with stock")
    now += 1
    check(not inventory.CarryWorldItem(follower, first), "consumed pickup cannot be claimed again")
    setup(inventory.CarryWorldItem(follower, second), "follower takes the world refill")
    check(
        #spawned == before + 2 and display:GetAttribute("RespawnAt") == firstDeadline,
        "world marker shows one timer for the earliest charge"
    )
    check(timers[#timers].Seconds == sample[2] - 1, "world refill uses the tier or special delay")
    inventory.ClearHeld(owner)
    inventory.ClearHeld(follower)
    now = firstDeadline
    timers[#timers].Run()
    check(#spawned == before + 3 and display:GetAttribute("RespawnAt") == nil, "earliest charge refills one pickup")
    checkPlacement(spawned[before + 3], station, 3)
    cleanup()
end
local announces = 0
component.Bind({ IngredientService = spawnService }, "AnnouncedIngredientSpawn", function()
    announces += 1
end)
local slowCommon = marker("Banana")
slowCommon:SetAttribute("RespawnSeconds", 40)
local cleanSlowCommon = attachments.AnnouncedIngredientSpawn(slowCommon)
spawned[#spawned]:Destroy()
check(timers[#timers].Seconds == 0, "slow Common spawn still has a reserve")
cleanSlowCommon()
announces = 0

local station = marker("Dragon_Fruit")
station:SetAttribute("MinRespawnSeconds", 240)
station:SetAttribute("MaxRespawnSeconds", 360)
local before = #spawned
local cleanup = attachments.AnnouncedIngredientSpawn(station)
local firstEvent = spawned[before + 1]
check(
    #spawned == before + 1 and ingredients.GetRecord(firstEvent).Item.Origin == "Event" and announces == 1,
    "one Event pickup spawns and announces"
)
random = 0.9
firstEvent:Destroy()
timers[#timers].Run()
check(announces == 1 and #spawned == before + 2, "immediate reserve refill stays quiet")
now += 1
random = 0
spawned[before + 2]:Destroy()
local display = station:FindFirstChild("IngredientSpawnDisplay")
local pendingEventTimer = timers[#timers]
check(
    pendingEventTimer.Seconds == 240 and display:GetAttribute("RespawnDuration") == 240,
    "a later charge with a shorter randomized duration can return first"
)
now += 240
pendingEventTimer.Run()
check(announces == 2 and #spawned == before + 3, "announced station publishes when a timed refill returns")
spawned[before + 3]:Destroy()
local remainingEventTimer = timers[#timers]
cleanup()
check(remainingEventTimer.Cancelled, "removing a station cancels its pending respawn")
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
