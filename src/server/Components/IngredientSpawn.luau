--!strict
local Reserve = require(script.Parent.Parent.Services.IngredientRefillReserve)
local SpawnDisplay = require(script.Parent.Parent.Services.IngredientSpawnDisplay)
local WorldUtil = require(script.Parent.Parent.Services.WorldUtil)
local Economy = require(game:GetService("ReplicatedStorage").Shared.Constants.Economy)
local IngredientSpawn = {}
local bound: { [Instance]: boolean } = {}

-- Also used by the Edit-mode authoring utility. Keep authored local orientation.
function IngredientSpawn.GetSpawnCFrame(marker: BasePart): CFrame
    return marker.CFrame * CFrame.new(0, marker.Size.Y / 2 + 3, 0)
end

-- Both marker types share the same one-item lifecycle. The callback is output only.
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
        local display = SpawnDisplay.Create(station, Vector3.new(0, station.Size.Y / 2 + 3, 0))
        local cooldowns: Reserve.State = {}
        local active: Instance? = nil
        local pending: thread? = nil
        local itemConnections: { RBXScriptConnection } = {}
        local function disconnectItem()
            for _, connection in itemConnections do
                connection:Disconnect()
            end
            table.clear(itemConnections)
        end
        local function refillDuration(): number
            return minSeconds + math.random() * (maxSeconds - minSeconds)
        end
        local function spawnItem(silent: boolean?)
            pending = nil
            if stopped or active or not station:IsDescendantOf(workspace) then
                return
            end
            local item = services.IngredientService.Spawn(id, IngredientSpawn.GetSpawnCFrame(station), nil, true, {
                Origin = if tag == "IngredientSpawn"
                    then "Market"
                    elseif tag == "AnnouncedIngredientSpawn" then "Event"
                    else "Unknown",
                FreezeUntilPickup = station:GetAttribute("FreezeSpawnedItem") == true,
            })
            if not item then
                local retry = refillDuration()
                SpawnDisplay.StartCooldown(display, workspace:GetServerTimeNow(), retry)
                pending = task.delay(retry, spawnItem)
                return
            end
            if services.AnnouncementService then
                services.AnnouncementService.TrackSpawn(item, id)
            end
            active = item
            display:SetAttribute("RespawnAt", nil)
            local function removed(destroying: boolean)
                if stopped or active ~= item then
                    return
                end
                active = nil
                disconnectItem()
                -- Retire a reparented item so returning it cannot duplicate station stock.
                if not destroying then
                    item:Destroy()
                end
                local now = workspace:GetServerTimeNow()
                local waitFor = Reserve.Spend(cooldowns, now, refillDuration())
                if waitFor then
                    local deadline = SpawnDisplay.StartCooldown(display, waitFor.StartedAt, waitFor.Duration)
                    pending = task.delay(math.max(0, deadline - now), spawnItem)
                else
                    -- Wait until the old instance has finished destroying.
                    pending = task.delay(0, function()
                        spawnItem(true)
                    end)
                end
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
            if onSpawn and not silent then
                onSpawn(station, id)
            end
        end
        local stationConnection: RBXScriptConnection? = nil
        local function cleanup()
            if stopped then
                return
            end
            stopped = true
            bound[station] = nil
            display:Destroy()
            if pending then
                task.cancel(pending)
                pending = nil
            end
            if stationConnection then
                stationConnection:Disconnect()
            end
            disconnectItem()
            local item = active
            active = nil
            if item then
                item:Destroy()
            end
        end
        stationConnection = station.Destroying:Connect(cleanup)
        spawnItem()
        return cleanup
    end)
end

function IngredientSpawn.Init(services: any)
    IngredientSpawn.Bind(services, "IngredientSpawn", nil)
end

return IngredientSpawn
