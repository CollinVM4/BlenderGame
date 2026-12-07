--!strict
local SpawnDisplay = require(script.Parent.Parent.Services.IngredientSpawnDisplay)
local WorldUtil = require(script.Parent.Parent.Services.WorldUtil)
local Economy = require(game:GetService("ReplicatedStorage").Shared.Constants.Economy)
local IngredientSpawn = {}
local bound: { [Instance]: boolean } = {}

-- Also used by the Edit-mode authoring utility. Keep authored local orientation.
function IngredientSpawn.GetSpawnCFrame(marker: BasePart): CFrame
    return marker.CFrame * CFrame.new(0, marker.Size.Y / 2 + 3, 0)
end

-- Both marker types share the slot lifecycle. The callback is output only.
function IngredientSpawn.Bind(services: any, tag: string, onSpawn: ((Instance, string) -> ())?)
    WorldUtil.BindTag(tag, function(station)
        if bound[station] then
            warn("[IngredientSpawn] Use only one spawn tag: " .. station:GetFullName())
            return nil
        end
        if not station:IsA("BasePart") then
            warn("[IngredientSpawn] Tag a BasePart: " .. station:GetFullName())
            return nil
        end
        local id = station:GetAttribute("IngredientId")
        local definition = if typeof(id) == "string" then services.IngredientService.GetDefinition(id) else nil
        if typeof(id) ~= "string" or not definition then
            warn("[IngredientSpawn] Set a valid IngredientId: " .. station:GetFullName())
            return nil
        end
        local minSeconds: number
        local maxSeconds: number
        if tag == "IngredientSpawn" then
            local seconds = Economy.SpecialRefillSeconds[id] or Economy.RefillSeconds[definition.JumpLocation]
            minSeconds, maxSeconds = seconds, seconds
        else
            -- Announced spawns retain their separate authored lifecycle.
            local configuredSeconds = station:GetAttribute("RespawnSeconds")
            local seconds = 5
            if
                typeof(configuredSeconds) == "number"
                and configuredSeconds == configuredSeconds
                and configuredSeconds > 0
                and configuredSeconds < math.huge
            then
                seconds = configuredSeconds
            end
            minSeconds, maxSeconds = seconds, seconds
            if onSpawn then
                local low = station:GetAttribute("MinRespawnSeconds")
                local high = station:GetAttribute("MaxRespawnSeconds")
                if
                    typeof(low) == "number"
                    and typeof(high) == "number"
                    and low > 0
                    and high >= low
                    and high < math.huge
                then
                    minSeconds, maxSeconds = low, high
                end
            end
        end

        bound[station] = true
        local stopped = false
        local cleanSlots: { () -> () } = {}
        local stockedCount = 0

        local function bindSlot(offset: Vector3)
            local display =
                SpawnDisplay.Create(station, definition.Rarity, Vector3.new(offset.X, station.Size.Y / 2 + 3, offset.Z))
            local active: Instance? = nil
            local pending: thread? = nil
            local itemConnections: { RBXScriptConnection } = {}
            local function disconnectItem()
                for _, connection in itemConnections do
                    connection:Disconnect()
                end
                table.clear(itemConnections)
            end
            local function scheduleRespawn(spawnItem: () -> ())
                local seconds = minSeconds + math.random() * (maxSeconds - minSeconds)
                SpawnDisplay.StartCooldown(display, workspace:GetServerTimeNow(), seconds)
                pending = task.delay(seconds, spawnItem)
            end
            local function spawnItem()
                pending = nil
                if stopped or active or not station:IsDescendantOf(workspace) then
                    return
                end
                local item = services.IngredientService.Spawn(
                    id,
                    IngredientSpawn.GetSpawnCFrame(station) * CFrame.new(offset.X, 0, offset.Z),
                    nil,
                    true,
                    {
                        Origin = if tag == "IngredientSpawn"
                            then "Market"
                            elseif tag == "AnnouncedIngredientSpawn" then "Event"
                            else "Unknown",
                        FreezeUntilPickup = station:GetAttribute("FreezeSpawnedItem") == true,
                    }
                )
                if not item then
                    scheduleRespawn(spawnItem)
                    return
                end
                if services.AnnouncementService then
                    services.AnnouncementService.TrackSpawn(item, id)
                end
                active = item
                stockedCount += 1
                display:SetAttribute("RespawnAt", nil)
                local function removed(destroying: boolean)
                    if stopped or active ~= item then
                        return
                    end
                    active = nil
                    stockedCount -= 1
                    disconnectItem()
                    -- Retire a reparented item so returning it cannot duplicate station stock.
                    if not destroying then
                        item:Destroy()
                    end
                    scheduleRespawn(spawnItem)
                end
                table.insert(
                    itemConnections,
                    item.Destroying:Connect(function()
                        removed(true)
                    end)
                )
                table.insert(
                    itemConnections,
                    item.AncestryChanged:Connect(function()
                        if not item:IsDescendantOf(workspace) then
                            removed(false)
                        end
                    end)
                )
                -- Announce a station becoming available once, even if two slots fill together.
                if onSpawn and stockedCount == 1 then
                    onSpawn(station, id)
                end
            end
            table.insert(cleanSlots, function()
                display:Destroy()
                if pending then
                    task.cancel(pending)
                    pending = nil
                end
                disconnectItem()
                if active then
                    active:Destroy()
                    active = nil
                end
            end)
            spawnItem()
        end

        local stationConnection: RBXScriptConnection? = nil
        local function cleanup()
            if stopped then
                return
            end
            stopped = true
            bound[station] = nil
            if stationConnection then
                stationConnection:Disconnect()
            end
            for _, cleanSlot in cleanSlots do
                cleanSlot()
            end
        end
        stationConnection = station.Destroying:Connect(cleanup)
        for index = 1, Economy.WorldSpawnSlots do
            bindSlot(SpawnDisplay.GetSlotOffset(station, index, Economy.WorldSpawnSlots))
        end
        return cleanup
    end)
end

function IngredientSpawn.Init(services: any)
    IngredientSpawn.Bind(services, "IngredientSpawn", nil)
end

return IngredientSpawn
