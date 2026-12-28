local player = instance("Player")
player.UserId = 7
player.Character = instance("Model")
player.CharacterRemoving = signal()
player:SetAttribute("PlotSessionId", "session")
services.Players.LocalPlayer = player
local gui = instance("PlayerGui")
gui.Parent = player
local plot = instance("Model")
plot.Parent = workspaceFake
plot:SetAttribute("OwnerUserId", 7)
plot:SetAttribute("PlotSessionId", "session")
services.UserInputService = { PreferredInput = "Touch" }
env.Enum.PreferredInput = { Touch = "Touch" }
env.Enum.ScreenInsets = { CoreUISafeInsets = "Safe" }
env.UDim = {
    new = function()
        return {}
    end,
}
env.UDim2.new = env.UDim.new
cache.DialogueTextStyle = { Apply = function() end }
local event = { OnClientEvent = signal() }
shared.Events.WaitForChild = function()
    return event
end
local prompts, checks = 0, 0
local permission = "denied"
services.SocialService = {
    CanSendGameInviteAsync = function()
        checks += 1
        if permission == "error" then
            error("service unavailable")
        end
        return permission == "allowed"
    end,
    PromptGameInvite = function(_, target, options)
        if target == player and options.LaunchData == "ticket" then
            prompts += 1
        end
    end,
}
local timeout
env.task.delay = function(seconds, callback)
    setup(seconds == 12, "read time")
    timeout = callback
end
local function open()
    cache.StandInviteController = nil
    event.OnClientEvent = signal()
    loadModule("StandInviteController").Init()
    event.OnClientEvent:Fire(plot, "session", "ticket")
    return gui:FindFirstChild("StandInvite")
end
local function click(copy)
    for _, object in gui:GetDescendants() do
        if object:IsA("TextButton") and object.Text == copy then
            object.Activated:Fire()
            return
        end
    end
    error("missing button " .. copy)
end
check(open() and checks == 0, "card appears before Roblox permission is checked")
click("Invite a Friend")
check(checks == 1 and prompts == 0 and gui:FindFirstChild("StandInvite"), "denial keeps a dismissible card")
permission = "error"
click("Invite a Friend")
check(checks == 2 and prompts == 0 and gui:FindFirstChild("StandInvite"), "service failure can be retried")
permission = "allowed"
click("Maybe Later")
event.OnClientEvent:Fire(plot, "session", "ticket")
check(not gui:FindFirstChild("StandInvite") and prompts == 0, "decline sticks")
open()
timeout()
check(not gui:FindFirstChild("StandInvite") and prompts == 0, "timeout is silent")
open()
plot:SetAttribute("TeammateUserId", 9)
plot:GetAttributeChangedSignal("TeammateUserId"):Fire()
check(not gui:FindFirstChild("StandInvite") and not open(), "full team closes and suppresses the offer")
plot:SetAttribute("TeammateUserId", nil)
open()
click("Invite a Friend")
check(prompts == 1 and not gui:FindFirstChild("StandInvite"), "only an explicit click forwards ticket")
