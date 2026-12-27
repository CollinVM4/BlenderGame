--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Intro = require(game:GetService("ReplicatedStorage").Shared.Constants.PreTutorialIntro)

local Service = {}

local function skyOrigin(landing: CFrame, plot: Instance?): Vector3
    local identity = if plot then plot:FindFirstChild("PlotIdentity") else nil
    local localMarker = if identity then identity:FindFirstChild(Intro.AttachmentName, true) else nil
    local mapFolder = workspace:FindFirstChild("PreTutorialIntro")
    local mapMarker = if mapFolder then mapFolder:FindFirstChild(Intro.AttachmentName, true) else nil
    for _, marker in { localMarker, mapMarker } do
        if marker and marker:IsA("Attachment") and marker.WorldPosition.Y > landing.Position.Y + 32 then
            return marker.WorldPosition + Vector3.new(0, Intro.MarkerLift, 0)
        end
    end
    return landing.Position + Vector3.new(0, Intro.FallbackHeight, 0)
end

-- Spawn markers can include clearance for physics. An anchored rig never settles
-- through that gap, so use its standing root height for the whole intro.
local function floorLanding(marker: CFrame, humanoid: Humanoid, root: BasePart): CFrame
    local excluded: { Instance } = {}
    for _, player in Players:GetPlayers() do
        local character = player.Character
        if character then
            table.insert(excluded, character)
        end
    end
    local ray = RaycastParams.new()
    ray.FilterDescendantsInstances = excluded
    ray.RespectCanCollide = true
    ray.CollisionGroup = root.CollisionGroup
    local floor = workspace:Raycast(marker.Position, Vector3.new(0, -16, 0), ray)
    if not floor then
        return marker
    end

    local height = root.Size.Y * 0.5 + humanoid.HipHeight
    if humanoid.RigType == Enum.HumanoidRigType.R6 then
        local leg = root.Parent and root.Parent:FindFirstChild("Left Leg")
        if not leg or not leg:IsA("BasePart") then
            return marker
        end
        height += leg.Size.Y
    end
    return marker + Vector3.new(0, floor.Position.Y + height - marker.Position.Y, 0)
end

-- This runs inside the existing first-character placement task. Its return releases the tutorial.
function Service.Play(
    player: Player,
    character: Model,
    humanoid: Humanoid,
    root: BasePart,
    landing: CFrame,
    plot: Instance?
)
    if
        player:GetAttribute("TutorialStage") ~= "ClaimPlot"
        or root.Anchored
        or workspace:GetAttribute("DisablePreTutorialIntro") == true
    then
        return
    end

    landing = floorLanding(landing, humanoid, root)
    local origin = skyOrigin(landing, plot)
    local start = workspace:GetServerTimeNow() + Intro.LeadSeconds
    local pivotOffset = root.CFrame:ToObjectSpace(character:GetPivot())
    local function active(): boolean
        return player.Parent ~= nil
            and player.Character == character
            and humanoid.Health > 0
            and root:IsDescendantOf(character)
            and character:IsDescendantOf(workspace)
    end

    local ok, message = pcall(function()
        root.Anchored = true
        root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
        character:PivotTo(Intro.RootFrame(origin, landing, 0) * pivotOffset)
        character:SetAttribute(Intro.OriginAttribute, origin)
        character:SetAttribute(Intro.LandingAttribute, landing)
        character:SetAttribute(Intro.StartAttribute, start)
        while active() and workspace:GetServerTimeNow() < start + Intro.LandAt do
            RunService.Heartbeat:Wait()
        end
        if not active() then
            return
        end

        -- Ground the avatar on impact, but keep movement locked through the camera push.
        character:PivotTo(landing * pivotOffset)
        root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
        humanoid:ChangeState(Enum.HumanoidStateType.Landed)
        while active() and workspace:GetServerTimeNow() < start + Intro.FinishAt do
            RunService.Heartbeat:Wait()
        end
    end)
    if active() then
        character:PivotTo(landing * pivotOffset)
    end
    if root.Parent then
        root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
        root.Anchored = false
    end
    character:SetAttribute(Intro.StartAttribute, nil)
    character:SetAttribute(Intro.OriginAttribute, nil)
    character:SetAttribute(Intro.LandingAttribute, nil)
    if not ok then
        warn("[PreTutorialIntro] " .. tostring(message))
    end
end

return Service
