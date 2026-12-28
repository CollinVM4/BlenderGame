local spawn = loadModule("InitialSpawnService")
local authority = sessionTestAuthority
spawn.Init({ TycoonService = authority })
authority.Init({ MemberChanged = spawn.ClearReservation })
local decor = instance("SpawnLocation")
local carrier = instance("Model")
carrier.Name = "Model"
decor.Name, decor.Parent, decor.Enabled = "SpawnLocation", carrier, true
local decal = instance("Decal")
decal.Parent = decor
spawn.DisableDecorativeSpawn(decor)
check(decor.Enabled, "ordinary spawn with a decal remains enabled")
local light = instance("PointLight")
light.Parent = decor
spawn.DisableDecorativeSpawn(light)
check(not decor.Enabled and decal.Parent == decor and light.Parent == decor, "late light disables only spawning")
decor.Enabled = true
spawn.DisableDecorativeSpawn(decor)
check(not decor.Enabled, "existing black hole decoration is excluded at startup")

carrier.Name, decor.Enabled = "Lobby", true
spawn.DisableDecorativeSpawn(decor)
check(decor.Enabled, "lit lobby spawn outside the decoration hierarchy stays enabled")

local timers = {}
env.task.delay = function(_, fn)
    table.insert(timers, fn)
end
local function plot(name, order, x, withMarker)
    local result = instance("Model")
    result.Name, result.Parent = name, workspaceFake
    result:SetAttribute("SpawnOrder", order)
    services.CollectionService:AddTag(result, "PlayerPlot")
    if withMarker ~= false then
        local identity = instance("Folder")
        identity.Name, identity.Parent = "PlotIdentity", result
        local marker = instance("Attachment")
        marker.Name, marker.Parent, marker.WorldCFrame = "PlayerSpawnOrigin", identity, frame(x, 4, 0)
    end
    return result
end
local last = plot("Plot1", 3, 30)
local first = plot("Plot20", 1, 10)
local second = plot("Plot3", 2, 20)
local function join()
    local p = instance("Player")
    p.Name, p.UserId, p.Parent = "Arrival", #allInstances, workspaceFake
    p.Character = instance("Model")
    p.Character.WaitForChild = p.Character.FindFirstChild
    local root = instance("Part")
    root.Name, root.Parent = "HumanoidRootPart", p.Character
    local humanoid = instance("Humanoid")
    humanoid.Parent, humanoid.Health = p.Character, 100
    spawn.ApplyCharacter(p, p.Character)
    return p
end
local a, b = join(), join()
flush()
check(
    a.Character.Position.X == 10 and b.Character.Position.X == 20,
    "concurrent arrivals reserve different plots in authored order"
)
check(not authority.GetPlot(a) and not authority.GetOwner(first), "spawn routing does not grant ownership")
local c = join()
flush()
check(c.Character.Position.X == 30, "third arrival routes to remaining plot")
local d = join()
flush()
check(d.Character.Position.X == 0, "all reserved retains default spawn")
check(authority.ClaimPlot(d, first, { ClaimRevision = 0 }), "reservation never blocks normal claims")
spawn.RemovePlayer(b)
local e = join()
flush()
check(e.Character.Position.X == 20, "leaving releases reservation")
for _, fn in timers do
    fn()
end
local f = join()
flush()
check(f.Character.Position.X == 20, "timeout releases unclaimed reservations while claimed plots stay excluded")
a.Character = instance("Model")
a.Character.WaitForChild = a.Character.FindFirstChild
spawn.ApplyCharacter(a, a.Character)
flush()
check(a.Character.Position.X == 0, "incomplete character stays put")
spawn.ClearReservation(f)
local marker = second:FindFirstChild("PlotIdentity"):FindFirstChild("PlayerSpawnOrigin")
marker:Destroy()
local g = join()
flush()
check(g.Character.Position.X == 30, "missing marker skipped safely")

check(authority.JoinSession(g, d, authority.GetRequestContext(d)), "arrival may join existing stand")
check(g:FindFirstChild("TutorialSpawnTarget").Value == nil, "joining releases arrival target")
local h = join()
flush()
check(h.Character.Position.X == 30, "join release makes target available to next arrival")
check(authority.ClaimPlot(h, last, { ClaimRevision = 0 }), "arrival may claim reserved target")
check(h:FindFirstChild("TutorialSpawnTarget").Value == nil, "claim releases arrival target")

-- Tutorial target rerouting remains separate from reservation/ownership/teleport.
local occupiedLater = plot("Plot4", 4, 40)
local replacementPlot = plot("Plot5", 5, 50)
local learner, reservedPeer = join(), join()
flush()
learner:SetAttribute("TutorialActive", true)
learner:SetAttribute("TutorialStage", "ClaimPlot")
local intruder = instance("Player")
intruder.Name, intruder.UserId, intruder.Parent = "Intruder", #allInstances, workspaceFake
setup(authority.ClaimPlot(intruder, occupiedLater, { ClaimRevision = 0 }), "another player claims intended target")
heartbeat:Fire(0.25)
check(learner:FindFirstChild("TutorialSpawnTarget").Value == nil, "replacement respects other arrival reservation")
for _, fn in timers do
    fn()
end
heartbeat:Fire(0.25)
check(
    learner:FindFirstChild("TutorialSpawnTarget").Value == replacementPlot,
    "unavailable intended plot reroutes deterministically after another reservation expires"
)
check(
    learner.Character.Position.X == 40 and not authority.GetPlot(learner),
    "hint reroute never teleports or assigns membership"
)
local arriving = join()
flush()
check(arriving.Character.Position.X == 50, "tutorial retarget does not reserve or block next arrival")

-- Every replacement character uses the current authoritative session, not the arrival hint.
local function replacement(p)
    local character = instance("Model")
    character.Parent = workspaceFake
    character.WaitForChild = character.FindFirstChild
    local root = instance("Part")
    root.Name, root.Parent = "HumanoidRootPart", character
    root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = vec(12, -80, 5), vec(1, 2, 3)
    local humanoid = instance("Humanoid")
    humanoid.Parent, humanoid.Health = character, 100
    p.Character = character
    return character, root, humanoid
end
local function respawn(p)
    local previous = p.Character:FindFirstChildOfClass("Humanoid")
    if previous then
        previous.Health = 0
    end
    local character, root = replacement(p)
    spawn.ApplyCharacter(p, character)
    flush()
    return character, root
end
for _ = 1, 3 do
    local character, root = respawn(d)
    check(
        character.Position.X == 10 and character.Position.Y == 7,
        "repeated owner deaths return above assigned marker"
    )
    check(
        root.AssemblyLinearVelocity.Magnitude == 0 and root.AssemblyAngularVelocity.Magnitude == 0,
        "respawn clears launch velocity"
    )
end
local teammate = respawn(g)
check(teammate.Position.X == 14 and teammate.Position.Y == 7, "teammate resets use team plot with horizontal clearance")
check(authority.GetPlot(g) == first, "respawn preserves team membership")
local unclaimed = respawn(a)
check(
    unclaimed.Position.X == 0 and unclaimed.Position.Y == 0,
    "reset respects other reservations when no target is free"
)

local rotatedMarker = first:FindFirstChild("PlotIdentity"):FindFirstChild("PlayerSpawnOrigin")
local originalFrame = rotatedMarker.WorldCFrame
rotatedMarker.WorldCFrame = frame(100, 20, 200)
rotatedMarker.WorldCFrame.RightVector = vec(0, 0, -1)
rotatedMarker.WorldCFrame.LookVector = vec(-1, 0, 0)
local rotatedOwner = respawn(d)
local rotatedTeammate = respawn(g)
check(
    rotatedOwner.Position.X == 100 and rotatedOwner.Position.Y == 23 and rotatedOwner.Position.Z == 200,
    "owner uses current attachment world transform plus height"
)
check(
    rotatedTeammate.Position.X == 100 and rotatedTeammate.Position.Y == 23 and rotatedTeammate.Position.Z == 196,
    "teammate clearance follows authored spawn orientation"
)
check(rotatedOwner:GetPivot().LookVector.X == -1, "respawn preserves marker facing")
local resolvedOwner, assignedOwner = spawn.GetAssignedSpawn(d)
local resolvedTeammate, assignedTeam = spawn.GetAssignedSpawn(g)
check(
    resolvedOwner and resolvedOwner.Position.X == 100 and resolvedOwner.Position.Y == 23 and assignedOwner == first,
    "shared spawn resolver matches rotated owner respawn"
)
check(
    resolvedTeammate and resolvedTeammate.Position.Z == 196 and assignedTeam == first,
    "shared spawn resolver matches rotated teammate offset"
)

rotatedMarker.WorldCFrame = originalFrame

-- Suspend precisely at the root wait to exercise membership changes during loading.
local function waitForRoot(p)
    local character = replacement(p)
    character.WaitForChild = function(self, name)
        coroutine.yield()
        return self:FindFirstChild(name)
    end
    local thread
    local spawnTask = env.task.spawn
    env.task.spawn = function(fn)
        thread = coroutine.create(fn)
        setup(coroutine.resume(thread), "respawn waits for root")
    end
    spawn.ApplyCharacter(p, character)
    env.task.spawn = spawnTask
    setup(coroutine.status(thread) == "suspended", "root loading suspended")
    return character, thread
end
local pendingCharacter, pending = waitForRoot(g)
setup(authority.LeaveTeam(g, authority.GetRequestContext(g)), "teammate leaves while loading")
setup(
    authority.ClaimPlot(g, replacementPlot, { ClaimRevision = replacementPlot:GetAttribute("PlotClaimRevision") or 0 }),
    "teammate claims a new plot while loading"
)
setup(coroutine.resume(pending), "new assignment resumes")
check(
    pendingCharacter.Position.X == 50 and pendingCharacter.Position.Y == 7,
    "root wait resolves reassigned plot instead of old team"
)

pendingCharacter, pending = waitForRoot(g)
authority.RemovePlayer(g)
setup(coroutine.resume(pending), "released assignment resumes")
check(
    pendingCharacter.Position.X == 0 and pendingCharacter.Position.Y == 0,
    "release during root wait respects outstanding reservation"
)
setup(
    authority.ClaimPlot(g, replacementPlot, { ClaimRevision = replacementPlot:GetAttribute("PlotClaimRevision") or 0 }),
    "reclaim for stale character checks"
)
pendingCharacter, pending = waitForRoot(g)
local currentCharacter = replacement(g)
setup(coroutine.resume(pending), "obsolete character resumes")
check(
    pendingCharacter.Position.X == 0 and currentCharacter.Position.X == 0,
    "obsolete respawn cannot move either character"
)
local deadCharacter, _, deadHumanoid = replacement(g)
deadHumanoid.Health = 0
spawn.ApplyCharacter(g, deadCharacter)
flush()
check(deadCharacter.Position.X == 0, "already dead character cannot be teleported")
local missingRoot = replacement(g)
missingRoot:FindFirstChild("HumanoidRootPart"):Destroy()
spawn.ApplyCharacter(g, missingRoot)
flush()
check(missingRoot.Position.X == 0, "missing root retains default placement")
local assignedMarker = replacementPlot:FindFirstChild("PlotIdentity"):FindFirstChild("PlayerSpawnOrigin")
assignedMarker:Destroy()
local noMarker = respawn(g)
check(noMarker.Position.X == 0, "assigned plot without marker never routes to an unrelated available plot")

-- Hold the intro at its yield point to verify the bootstrap handoff on first arrival and reset.
local scenes, handoffs = 0, 0
spawn.Init({
    TycoonService = authority,
    PreTutorialIntroService = {
        Play = function(_, _, _, _, landing, target)
            check(landing.Position.X == 60 and target.Name == "Plot6", "intro uses the selected plot marker")
            scenes += 1
            coroutine.yield()
        end,
    },
})
local function ready()
    handoffs += 1
end
local function beginArrival()
    local p = instance("Player")
    p.Name, p.UserId, p.Parent = "Newcomer", #allInstances, workspaceFake
    local character = replacement(p)
    local thread
    local spawnTask = env.task.spawn
    env.task.spawn = function(fn)
        thread = coroutine.create(fn)
        setup(coroutine.resume(thread), "first arrival starts")
    end
    spawn.ApplyCharacter(p, character, ready)
    env.task.spawn = spawnTask
    return p, thread
end

local overflow = beginArrival()
check(scenes == 0 and handoffs == 1, "no valid plot skips intro and releases tutorial")
handoffs = 0
local sixth = plot("Plot6", 6, 60)
local newcomer, intro = beginArrival()
check(scenes == 1 and handoffs == 0, "tutorial waits for the first-arrival scene")
setup(coroutine.resume(intro), "intro finishes")
check(handoffs == 1, "finishing the intro releases the tutorial")
spawn.ApplyCharacter(newcomer, replacement(newcomer), ready)
flush()
check(scenes == 1 and handoffs == 2, "respawn hands off immediately without replaying the intro")

spawn.RemovePlayer(newcomer)
local resetting, interrupted = beginArrival()
local seventh = plot("Plot7", 7, 70)
setup(authority.ClaimPlot(overflow, sixth, { ClaimRevision = 0 }), "claim during intro")
local nextCharacter = replacement(resetting)
spawn.ApplyCharacter(resetting, nextCharacter, ready)
flush()
check(
    nextCharacter.Position.X == 70 and resetting:FindFirstChild("TutorialSpawnTarget").Value == seventh,
    "reset after another claim updates both placement and hint"
)
setup(coroutine.resume(interrupted), "interrupted intro returns")
check(scenes == 2 and handoffs == 3, "reset only hands off the current character")

spawn.Init({ TycoonService = authority })
local host = instance("Player")
host.Name = "Host"
host.UserId, host.Parent = 12345, services.Players
local stand = plot("Host", 100, 1000)
plot("Near", 101, 1005)
plot("Next", 102, 1010)
setup(authority.ClaimPlot(host, stand, { ClaimRevision = 0 }), "host claims")
services.Players.GetPlayerByUserId = function(_, id)
    return if id == host.UserId then host else nil
end
env.os.time = function()
    return 864000
end
local rewards = loadModule("StandInviteService")
local deps = { TycoonService = authority, StandInviteService = rewards }
rewards.Init(deps)
spawn.Init(deps)
local ticket
local offers = 0
shared.Events:FindFirstChild("StandInvite").FireClient = function(_, recipient, target, session, code)
    setup(recipient == host and target == stand and session == authority.GetSessionId(host), "private offer")
    offers += 1
    ticket = code
end
local ledger
services.DataStoreService = {
    GetDataStore = function()
        return {
            UpdateAsync = function(_, key, transform)
                local result = transform(ledger)
                ledger = result or ledger
                return result
            end,
        }
    end,
}
local function visit(follow, friends, code, userId)
    local p = instance("Player")
    p.UserId, p.Parent = userId or #allInstances, services.Players
    p.FollowUserId = if follow then host.UserId else 0
    p.GetJoinData = function()
        return { LaunchData = code or "stand:12345" }
    end
    p.IsFriendsWithAsync = function(_, id)
        return friends and id == host.UserId
    end
    spawn.ApplyCharacter(p, (replacement(p)))
    flush()
    return p
end
local stranger = visit(false, false)
check(not authority.GetPlot(stranger), "launch data alone cannot join even an open team")
spawn.RemovePlayer(stranger)
setup(authority.SetJoinMode(host, "Closed", authority.GetRequestContext(host)), "host closes team")
local follower = visit(true, true)
check(
    not authority.GetPlot(follower) and follower.Character.Position.X == 1005,
    "closed team routes follower to nearest free spawn"
)
setup(authority.SetJoinMode(host, "FriendsOnly", authority.GetRequestContext(host)), "host allows friends")
local session = authority.GetSessionId(host)
rewards.Offer(host, session)
rewards.Offer(host, session)
check(offers == 1 and ticket, "only one offer per owner")
local direct = visit(true, true)
flush()
check(authority.GetPlot(direct) == stand and authority.GetCash(host) == 0, "normal joins do not pay")
authority.RemovePlayer(direct)
local invited = visit(false, true, ticket)
flush()
check(authority.GetCash(host) == 20000 and authority.GetCash(invited) == 20000, "one shared bonus")
check(
    authority.GetPlot(invited) == stand and invited.Character.Position.X == 1004,
    "invited friend joins and uses teammate offset"
)
spawn.ApplyCharacter(invited, (replacement(invited)))
flush()
check(
    invited.Character.Position.X == 1004 and authority.GetCash(host) == 20000,
    "invited teammate respawns at the assigned stand without another bonus"
)
local overflow = visit(true, true)
check(not authority.GetPlot(overflow) and overflow.Character.Position.X == 1010, "full team skips reserved neighbor")

authority.RemovePlayer(invited)
local function redeem(id)
    local guest = visit(true, true, ticket, id)
    flush()
    authority.RemovePlayer(guest)
    return authority.GetCash(host)
end
check(redeem(invited.UserId) == 20000, "rejoining cannot pay twice")
check(redeem(90101) == 40000 and redeem(90102) == 60000, "distinct friends count")
check(redeem(90103) == 60000, "daily cap")
ledger.day -= 1
check(redeem(90103) == 80000 and redeem(90101) == 80000, "new day resets cap but preserves unique friends")
services.DataStoreService.GetDataStore = function()
    error("offline")
end
check(redeem(90104) == 80000, "storage failure cannot bypass limits")
