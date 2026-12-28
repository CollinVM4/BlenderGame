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
local prompts = 0
services.SocialService = {
    CanSendGameInviteAsync = function()
        return true
    end,
    PromptGameInvite = function(_, target, options)
        if target == player and options.LaunchData == "ticket" then
            prompts += 1
        end
    end,
}
local upgradesOpen = false
local changed
cache.MenuNotifications = {
    IsOpen = function(id)
        return id == "Upgrades" and upgradesOpen
    end,
    OnChanged = function(id, callback)
        setup(id == "Upgrades", "observe the upgrades menu")
        changed = callback
        return function()
            changed = nil
        end
    end,
}
local function menu(value)
    upgradesOpen = value
    if changed then
        changed()
    end
end
local timeout, duration, resume
env.task.delay = function(seconds, callback)
    if seconds == 1 then
        resume = callback
    else
        duration, timeout = seconds, callback
    end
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
menu(true)
local card = open()
check(card and not card.Enabled and not timeout, "no card or countdown over Upgrades")
menu(false)
local stale = resume
menu(true)
stale()
check(not card.Enabled, "reopening during the grace period prevents a flash")
menu(false)
resume()
check(card.Enabled and duration == 12, "full read time after closing Upgrades")
now += 4
menu(true)
click("Invite a Friend")
check(not card.Enabled and prompts == 0, "opening Upgrades hides the card and blocks queued clicks")
local oldTimeout = timeout
menu(false)
resume()
oldTimeout()
check(card.Enabled and card.Parent and duration == 8, "only visible seconds count")
timeout()
check(not card.Parent and not changed, "timeout also releases the menu observer")
menu(true)
local pending = open()
plot:SetAttribute("JoinMode", "Closed")
plot:GetAttributeChangedSignal("JoinMode"):Fire()
menu(false)
check(not pending.Parent and not changed, "no stale offer after the stand closes")
plot:SetAttribute("JoinMode", "Open")
check(open() and prompts == 0, "offer does not open native picker")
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
