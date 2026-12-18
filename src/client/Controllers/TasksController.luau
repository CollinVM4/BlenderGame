--!strict
local Players = game:GetService("Players")
local Gui = require(script.Parent.Parent.UI.TasksGui)
local Profile = require(game:GetService("ReplicatedStorage").Shared.ClaimProfile)
local Controller = {}
local started = false

function Controller.Init()
    if started then
        return
    end
    started = true
    task.spawn(function()
        local player = Players.LocalPlayer
        local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
        local render = Gui.Create(playerGui)
        local refresh = Profile.Wrap("tasks.refresh", function()
            render(Gui.Entries(player))
        end)
        local pending = false
        local function schedule()
            if pending then
                return
            end
            pending = true
            task.defer(function()
                pending = false
                refresh()
            end)
        end
        for _, name in
            {
                "TutorialStage",
                "FarmTutorialStage",
                "TasksTutorialComplete",
                "TasksTutorialReward",
                "TasksServeThreshold",
                "TasksServeTotal",
                "TasksServeReward",
                "TasksStealTarget",
                "TasksStealProgress",
                "TasksStealReward",
            }
        do
            player:GetAttributeChangedSignal(name):Connect(schedule)
        end
        local function hideLegacy(obj: Instance)
            if
                obj.Name == "TaskList"
                or obj.Name == "Tasks"
                or obj.Name == "Tasks_panel"
                or obj:GetAttribute("BlenderUI") == "Panel:Tasks"
            then
                Gui.HideLegacy(obj)
            end
        end
        playerGui.DescendantAdded:Connect(hideLegacy)
        for _, obj in playerGui:GetDescendants() do
            hideLegacy(obj)
        end
        refresh()
    end)
end
return Controller
