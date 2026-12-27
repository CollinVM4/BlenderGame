--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Config = require(ReplicatedStorage.Shared.Constants.StandIdentity)
local Profile = require(ReplicatedStorage.Shared.ClaimProfile)
local Editor = require(script.Parent.Parent.UI.StandNameEditor)
local TurbineCamera = require(script.Parent.TurbineCameraController)
local Controller = {}
local player = Players.LocalPlayer
type Sequence = {
    Plot: Instance,
    Marker: BasePart,
    Character: Model,
    Camera: Camera,
    Context: any,
    CameraType: Enum.CameraType,
    Subject: (Humanoid | BasePart)?,
    From: CFrame,
    RootPosition: Vector3,
    Tween: Tween?,
    Closing: boolean,
    Saving: boolean,
    FocusUsed: boolean,
    FromClaim: boolean,
    Saved: boolean,
}
type OwnerName = {
    Plot: Instance,
    SessionId: string,
    Revision: number,
    Text: string,
}
local current: Sequence? = nil
local ownerName: OwnerName? = nil
local signRefreshElapsed = 0
local signRefreshInterval = 0.15
local signLayers = { "Shadow", "Depth2", "Depth1", "Main" }
local ui: Editor.View
local remote: RemoteFunction
local initialized = false
local version = 0
local suspended = false

function Controller.SetSuspended(value: boolean): boolean
    local previous = suspended
    suspended = value
    return previous
end

local function humanoid(): Humanoid?
    return if player.Character then player.Character:FindFirstChildOfClass("Humanoid") else nil
end

local function restore(sequence: Sequence)
    if sequence.Tween then
        sequence.Tween:Cancel()
    end
    sequence.Camera:SetAttribute("StandNameEditorActive", nil)
    local subject = humanoid()
    sequence.Camera.CameraSubject = subject or sequence.Subject
    -- Never restore a borrowed Scriptable camera after this editor owns it.
    sequence.Camera.CameraType = if sequence.CameraType == Enum.CameraType.Scriptable
        then Enum.CameraType.Custom
        else sequence.CameraType
end

local function ownsPlot(plot: Instance, sessionId: string): boolean
    return player:GetAttribute("PlotSessionId") == sessionId
        and plot:GetAttribute("PlotSessionId") == sessionId
        and plot:GetAttribute("OwnerUserId") == player.UserId
end

local function inviteAfterClaim(sequence: Sequence, token: number)
    local plot = sequence.Plot
    local function eligible()
        return token == version
            and not suspended
            and player.Character == sequence.Character
            and player.Parent == Players
            and ownsPlot(plot, sequence.Context.PlotSessionId)
            and not plot:GetAttribute("TeammateUserId")
            and plot:GetAttribute("JoinMode") ~= "Closed"
    end
    if not sequence.FromClaim or not sequence.Saved or not eligible() then
        return
    end
    local social = game:GetService("SocialService")
    local ok, allowed = pcall(function()
        return social:CanSendGameInviteAsync(player)
    end)
    if ok and allowed and eligible() then
        local options = Instance.new("ExperienceInviteOptions")
        options.LaunchData = "stand:" .. tostring(player.UserId)
        pcall(function()
            social:PromptGameInvite(player, options)
        end)
    end
end

function Controller.Close(immediate: boolean?)
    version += 1
    local token = version
    local sequence = current
    if not sequence then
        return
    end
    local wasClosing = sequence.Closing
    sequence.Closing = true
    ui.Hide(if immediate then "immediate cancellation" else "Close")
    if sequence.Tween then
        sequence.Tween:Cancel()
    end
    if immediate or wasClosing then
        current = nil
        restore(sequence)
        return
    end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    local offset = if root and root:IsA("BasePart") then root.Position - sequence.RootPosition else Vector3.zero
    local tween = TweenService:Create(
        sequence.Camera,
        TweenInfo.new(Config.CameraOutSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
        { CFrame = sequence.From + offset }
    )
    sequence.Tween = tween
    tween:Play()
    task.spawn(function()
        tween.Completed:Wait()
        if token ~= version or current ~= sequence then
            return
        end
        current = nil
        restore(sequence)
        inviteAfterClaim(sequence, token)
    end)
end

local function setLocalSign(plot: Instance, text: string)
    local area = plot:FindFirstChild("Customer Area")
    local sign = if area then area:FindFirstChild("Dynamic Sign Text") else nil
    local gui = if sign then sign:FindFirstChild("SurfaceGui") else nil
    local root = if gui and gui:IsA("SurfaceGui") then gui:FindFirstChild("TextRoot") else nil
    if not root then
        return
    end
    for _, layer in signLayers do
        local label = root:FindFirstChild(layer)
        if label and label:IsA("TextLabel") and label.Text ~= text then
            label.Text = text
        end
    end
end

local function refreshOwnerName()
    local saved = ownerName
    if not saved then
        return
    end
    local plot = saved.Plot
    local streamedIn = plot:IsDescendantOf(workspace)
    local stillInSession = player:GetAttribute("PlotSessionId") == saved.SessionId
    if not stillInSession or (streamedIn and not ownsPlot(plot, saved.SessionId)) then
        ownerName = nil
        setLocalSign(plot, tostring(plot:GetAttribute("StandName") or ""))
    elseif streamedIn then
        setLocalSign(plot, saved.Text)
    end
end

local function valid(sequence: Sequence): boolean
    local subject = humanoid()
    return type(sequence.Context.PlotSessionId) == "string"
        and type(sequence.Context.MembershipRevision) == "number"
        and type(sequence.Context.StandNameRevision) == "number"
        and player.Parent ~= nil
        and player.Character == sequence.Character
        and sequence.Character:IsDescendantOf(workspace)
        and subject ~= nil
        and subject.Health > 0
        and workspace.CurrentCamera == sequence.Camera
        and sequence.Plot:IsDescendantOf(workspace)
        and sequence.Marker.Parent == sequence.Plot
        and sequence.Plot:FindFirstChild("SignCamera") == sequence.Marker
        and ownsPlot(sequence.Plot, sequence.Context.PlotSessionId)
        and sequence.Plot:GetAttribute("PlotMembershipRevision") == sequence.Context.MembershipRevision
end

function Controller.OpenNameEditor(plot: Instance, fromClaim: boolean?)
    if suspended then
        return
    end
    Controller.Close(true)
    if not initialized then
        return
    end
    TurbineCamera.ReleaseCamera()
    local marker = plot:FindFirstChild("SignCamera")
    local camera, character = workspace.CurrentCamera, player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if
        not camera
        or not character
        or not root
        or not root:IsA("BasePart")
        or not marker
        or not marker:IsA("BasePart")
    then
        return
    end
    local sequence: Sequence = {
        Plot = plot,
        Marker = marker,
        FromClaim = fromClaim == true,
        Saved = false,
        Camera = camera,
        Character = character,
        Context = {
            PlotSessionId = plot:GetAttribute("PlotSessionId"),
            MembershipRevision = plot:GetAttribute("PlotMembershipRevision"),
            StandNameRevision = plot:GetAttribute("StandNameRevision"),
        },
        CameraType = camera.CameraType,
        Subject = camera.CameraSubject,
        From = camera.CFrame,
        RootPosition = root.Position,
        Closing = false,
        Saving = false,
        FocusUsed = false,
    }
    if not valid(sequence) then
        return
    end
    current = sequence
    local token = version
    camera:SetAttribute("StandNameEditorActive", true)
    camera.CameraType = Enum.CameraType.Scriptable
    local tween = TweenService:Create(
        camera,
        TweenInfo.new(Config.CameraInSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
        { CFrame = marker.CFrame }
    )
    sequence.Tween = tween
    tween:Play()
    task.spawn(function()
        tween.Completed:Wait()
        if token ~= version or current ~= sequence then
            return
        end
        if not valid(sequence) then
            Controller.Close(true)
            return
        end
        local saved = ownerName
        local publicName = tostring(plot:GetAttribute("StandName") or "")
        ui.Box.PlaceholderText = publicName
        ui.Box.Text = if saved
                and saved.Plot == plot
                and saved.SessionId == sequence.Context.PlotSessionId
            then saved.Text
            else Config.Normalize(publicName) or ""
        ui.Status.Text, ui.Save.Text = "you can rename at anytime in settings.", "SAVE"
        ui.Show()
        task.delay(3, function()
            if
                token == version
                and current == sequence
                and not sequence.Closing
                and not sequence.FocusUsed
                and ui.Gui.Enabled
                and valid(sequence)
            then
                ui.Box:CaptureFocus()
            end
        end)
    end)
end

Controller.OpenNameEditor = Profile.Wrap("stand.openEditor", Controller.OpenNameEditor)
function Controller.Init()
    if initialized then
        return
    end
    initialized = true
    remote = ReplicatedStorage.Shared.Events:WaitForChild("SetStandName") :: RemoteFunction
    ui = Editor.Create(player:WaitForChild("PlayerGui"), function()
        ui.TraceSelection("Save requested")
        local sequence = current
        if not sequence or sequence.Closing or sequence.Saving or not ui.Gui.Enabled then
            return
        end
        local raw = ui.Box.Text
        local text = Config.Normalize(raw)
        if not text then
            ui.Status.Text = string.format("Enter a name of 1–%d characters.", Config.MaxCharacters)
            return
        end
        sequence.Saving = true
        ui.Save.Text = "SAVING…"
        task.spawn(function()
            local ok, success, message = pcall(function()
                return remote:InvokeServer(sequence.Plot, raw, sequence.Context)
            end)
            local plot, sessionId = sequence.Plot, sequence.Context.PlotSessionId
            if ok and success and type(message) == "string" and ownsPlot(plot, sessionId) then
                local revision = sequence.Context.StandNameRevision + 1
                local saved = ownerName
                if not saved or saved.SessionId ~= sessionId or saved.Revision < revision then
                    if saved and saved.SessionId ~= sessionId then
                        refreshOwnerName()
                    end
                    ownerName = { Plot = plot, SessionId = sessionId, Revision = revision, Text = message }
                    refreshOwnerName()
                end
            end
            if current ~= sequence or sequence.Closing then
                return
            end
            sequence.Saving = false
            ui.Save.Text = "SAVE"
            if ok and success then
                sequence.Saved = true
                if type(message) == "string" then
                    ui.Box.Text = message
                end
                Controller.Close()
            else
                ui.Status.Text = if ok and type(message) == "string" then message else "Could not save. Try again."
            end
        end)
    end, function()
        Controller.Close()
    end)
    ui.Box.Focused:Connect(function()
        if current and ui.Gui.Enabled then
            current.FocusUsed = true
        end
    end)
    UserInputService.InputBegan:Connect(function(input)
        if ui.Gui.Enabled and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
            ui.TraceSelection(if input.KeyCode == Enum.KeyCode.Escape then "Escape" else "Button B")
            Controller.Close()
        end
    end)
    local function cancel()
        Controller.Close(true)
    end
    player.CharacterRemoving:Connect(cancel)
    player.CharacterAdded:Connect(cancel)
    player.AncestryChanged:Connect(function()
        if player.Parent == nil then
            cancel()
        end
    end)
    workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(cancel)
    ui.Gui.AncestryChanged:Connect(function()
        if not ui.Gui:IsDescendantOf(player) then
            cancel()
        end
    end)
    ui.Gui:GetPropertyChangedSignal("Enabled"):Connect(function()
        if current and not current.Closing and not ui.Gui.Enabled then
            Controller.Close()
        end
    end)
    RunService.Heartbeat:Connect(function(dt)
        if current and not valid(current) then
            cancel()
        end
        if ownerName then
            signRefreshElapsed += dt
            if signRefreshElapsed >= signRefreshInterval then
                signRefreshElapsed = 0
                refreshOwnerName()
            end
        end
    end)
    local claimed = ReplicatedStorage.Shared.Events:WaitForChild("PlotClaimed") :: RemoteEvent
    claimed.OnClientEvent:Connect(function(plot: Instance, id: string, revision: number)
        Profile.Claim("client.PlotClaimed", { Session = id, Revision = revision })
        Controller.Close(true)
        local token = version
        -- Remote events and replicated attributes can arrive on different frames.
        task.spawn(function()
            local deadline = os.clock() + 3
            repeat
                if token ~= version or not plot:IsDescendantOf(workspace) then
                    return
                end
                if
                    plot:GetAttribute("PlotSessionId") == id
                    and player:GetAttribute("PlotSessionId") == id
                    and plot:GetAttribute("PlotMembershipRevision") == revision
                then
                    Profile.Mark("stand.attributesReady", { Session = id })
                    Controller.OpenNameEditor(plot, true)
                    return
                end
                RunService.Heartbeat:Wait()
            until os.clock() >= deadline
        end)
    end)
end

return Controller
