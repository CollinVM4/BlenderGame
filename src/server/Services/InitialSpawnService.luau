--!strict
local Spawn = {}
local deps: any
local spawnReservationByPlot: { [Instance]: Player } = {}
local spawnReservationByPlayer: { [Player]: Instance } = {}
local claimHintPlotByPlayer: { [Player]: Instance } = {}
local attempted: { [Player]: boolean } = {}
-- The black hole decal carrier is a real SpawnLocation. Keep its visuals but
-- exclude it from Roblox's native spawn selection before character routing.
function Spawn.DisableDecorativeSpawn(item: Instance)
    local pad = if item:IsA("PointLight") or item:IsA("Decal") then item.Parent else item
    if
        pad
        and pad:IsA("SpawnLocation")
        and pad.Name == "SpawnLocation"
        and pad.Parent
        and pad.Parent:IsA("Model")
        and pad.Parent.Name == "Model"
        and pad:FindFirstChildOfClass("PointLight")
        and pad:FindFirstChildOfClass("Decal")
    then
        pad.Enabled = false
    end
end

local function spawnMarker(plot: Instance): Attachment?
    local identity = plot:FindFirstChild("PlotIdentity")
    local marker = if identity then identity:FindFirstChild("PlayerSpawnOrigin") else nil
    return if marker and marker:IsA("Attachment") then marker else nil
end

local function availableTarget(player: Player, near: Vector3?): (Instance?, Attachment?)
    local closest: Instance? = nil
    local closestMarker: Attachment? = nil
    local best = math.huge
    for _, plot in deps.TycoonService.GetOrderedPlots() do
        local marker = spawnMarker(plot)
        if
            deps.TycoonService.IsPlotAvailable(plot)
            and (not spawnReservationByPlot[plot] or spawnReservationByPlot[plot] == player)
            and marker
        then
            if not near then
                return plot, marker
            end
            local distance = (marker.WorldCFrame.Position - near).Magnitude
            if distance < best then
                closest, closestMarker, best = plot, marker, distance
            end
        end
    end
    return closest, closestMarker
end
function Spawn.Init(services: any)
    deps = services
    local elapsed = 0
    game:GetService("RunService").Heartbeat:Connect(function(dt)
        elapsed += dt
        if elapsed < 0.25 then
            return
        end
        elapsed = 0
        for player, intended in claimHintPlotByPlayer do
            if
                player.Parent ~= nil
                and player:GetAttribute("TutorialActive") == true
                and player:GetAttribute("TutorialStage") == "ClaimPlot"
                and not deps.TycoonService.GetPlot(player)
                and not deps.TycoonService.IsPlotAvailable(intended)
            then
                -- Retarget help only when the intended plot becomes unavailable.
                -- No teleport, ownership, renewed timeout or additional spawn reservation.
                local nextTarget = availableTarget(player, nil)
                local value = player:FindFirstChild("TutorialSpawnTarget")
                if value and value:IsA("ObjectValue") then
                    value.Value = nextTarget
                end
                if nextTarget then
                    claimHintPlotByPlayer[player] = nextTarget
                end
            end
        end
    end)
end
function Spawn.ClearReservation(player: Player, preserveHint: boolean?)
    local plot = spawnReservationByPlayer[player]
    if plot and spawnReservationByPlot[plot] == player then
        spawnReservationByPlot[plot] = nil
    end
    spawnReservationByPlayer[player] = nil
    if not preserveHint then
        claimHintPlotByPlayer[player] = nil
    end
    local target = player:FindFirstChild("TutorialSpawnTarget")
    if target and target:IsA("ObjectValue") and (not preserveHint or target.Value == plot) then
        target.Value = nil
    end
end
-- Shared, read-only assigned-plot resolution. Never reserves or claims an unowned plot.
-- Returns a model pivot, matching the existing assigned-character respawn placement.
function Spawn.GetAssignedSpawn(player: Player): (CFrame?, Instance?)
    local plot = deps.TycoonService.GetPlot(player)
    if not plot or not plot:IsDescendantOf(workspace) then
        return nil, nil
    end
    local origin = spawnMarker(plot)
    if not origin then
        return nil, plot
    end
    local at = origin.WorldCFrame * CFrame.new(0, 3, 0)
    if deps.TycoonService.GetOwner(plot) ~= player then
        at *= CFrame.new(4, 0, 0)
    end
    return at, plot
end

-- Launch data is only a hint. Verify the relationship and use normal team policy.
local function routeFriend(player: Player, character: Model, humanoid: Humanoid): Vector3?
    local ok, data = pcall(function()
        return player:GetJoinData().LaunchData
    end)
    local launchData = if ok and type(data) == "string" then data else ""
    local follow = player.FollowUserId
    local sender = launchData:match("^stand:(%d+)$") or launchData:match("^stand:(%d+):[%w%-]+$")
    local id = if follow and follow > 0 then follow elseif sender then tonumber(sender) else nil
    if not id or id == player.UserId then
        return nil
    end
    local players = game:GetService("Players")
    local friend = players:GetPlayerByUserId(id)
    if not friend then
        return nil
    end
    local verified, connected = pcall(function()
        return player:IsFriendsWithAsync(friend.UserId)
    end)
    local authority = deps.TycoonService
    if
        not verified
        or not connected
        or friend.Parent ~= players
        or player.Parent ~= players
        or player.Character ~= character
        or humanoid.Health <= 0
        or authority.GetPlot(player)
    then
        return nil
    end
    local plot = authority.GetPlot(friend)
    if not plot then
        plot = spawnReservationByPlayer[friend]
    end
    local marker = if plot then spawnMarker(plot) else nil
    if plot and marker and authority.GetOwner(plot) == friend then
        if authority.RequestJoin(player, plot, authority.GetRequestContext(friend)) and deps.StandInviteService then
            deps.StandInviteService.Joined(friend, player, launchData)
        end
    end
    return if marker then marker.WorldCFrame.Position else nil
end

function Spawn.ApplyCharacter(player: Player, character: Model, onPlaced: (() -> ())?)
    local firstArrival = not attempted[player]
    attempted[player] = true -- Only the intro and friend routing run on the first character.
    task.spawn(function()
        local root = character:WaitForChild("HumanoidRootPart", 10)
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if
            not root
            or not root:IsA("BasePart")
            or not humanoid
            or humanoid.Health <= 0
            or player.Parent == nil
            or player.Character ~= character
        then
            return
        end
        local near: Vector3? = nil
        if firstArrival and not deps.TycoonService.GetPlot(player) then
            near = routeFriend(player, character, humanoid)
            if not player.Parent or player.Character ~= character or humanoid.Health <= 0 then
                return
            end
        end
        -- Resolve after the root and friendship waits so a release, team change or reassignment cannot
        -- send this character to a stale session. Nothing below yields before PivotTo.
        local assignedSpawn, assignedPlot = Spawn.GetAssignedSpawn(player)
        if assignedSpawn then
            character:PivotTo(assignedSpawn)
            root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
        elseif not assignedPlot then
            local plot, marker = availableTarget(player, near)
            if spawnReservationByPlayer[player] ~= plot then
                Spawn.ClearReservation(player)
                if plot then
                    spawnReservationByPlot[plot], spawnReservationByPlayer[player] = player, plot
                    task.delay(25, function()
                        if spawnReservationByPlayer[player] == plot then
                            Spawn.ClearReservation(player, true)
                        end
                    end)
                end
            end
            if plot and marker then
                claimHintPlotByPlayer[player] = plot
                local target = player:FindFirstChild("TutorialSpawnTarget") or Instance.new("ObjectValue")
                if target:IsA("ObjectValue") then
                    target.Name, target.Value, target.Parent = "TutorialSpawnTarget", plot, player
                end
                -- Attachment specifies HRP, whereas PivotTo specifies the model pivot.
                local landing = marker.WorldCFrame
                character:PivotTo(landing * root.CFrame:ToObjectSpace(character:GetPivot()))
                root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
                if firstArrival and deps.PreTutorialIntroService then
                    deps.PreTutorialIntroService.Play(player, character, humanoid, root, landing, plot)
                end
            end
        end
        if onPlaced and humanoid.Health > 0 and player.Character == character and player.Parent then
            onPlaced()
        end
    end)
end
function Spawn.RemovePlayer(player: Player)
    Spawn.ClearReservation(player)
    attempted[player] = nil
end
return Spawn
