-- Exercise the actual controller against a PlayerGui with no Framewisp assets.
env.UDim2.new = function(x, ox, y, oy)
    return { X = { Scale = x, Offset = ox }, Y = { Scale = y, Offset = oy } }
end
env.Enum.TextXAlignment.Right = "Right"
local player = instance("Player")
local playerGui = instance("PlayerGui")
playerGui.Name = "PlayerGui"
playerGui.Parent = player
playerGui.DescendantAdded = signal()
player.WaitForChild = player.FindFirstChild
services.Players.LocalPlayer = player
local function set(key, value)
    player:SetAttribute(key, value)
    player:GetAttributeChangedSignal(key):Fire()
end
local controller = loadModule("TasksController")
controller.Init()
controller.Init()
flush()
local screen = playerGui:FindFirstChild("SessionTasks")
check(screen and not screen.Enabled and not screen.ResetOnSpawn, "waits for authoritative values and survives resets")
set("TutorialStage", "ClaimPlot")
set("TasksTutorialComplete", false)
set("TasksTutorialReward", 5000)
flush()
local list = screen:FindFirstChild("Objectives")
local first = list:FindFirstChild("Task1")
local function text(row, name)
    return row:FindFirstChild(name).Text
end
check(screen.Enabled and #playerGui:GetChildren() == 1, "single standalone HUD")
check(text(first, "Objective") == "Claim a plot" and text(first, "Progress") == "", "no invented tutorial fraction")
check(text(first, "Reward") == "Tutorial reward $5,000" and not list:FindFirstChild("Task2"), "no zero placeholders")
set("TasksStealTarget", 10)
set("TasksStealProgress", 4)
set("TasksStealReward", 2500.9)
flush()
check(not list:FindFirstChild("Task2"), "theft stays hidden during onboarding")
for _, pair in
    {
        { "Counter", "Make your first smoothie" },
        { "Dispenser", "Make your first smoothie" },
        { "Serve", "Serve your first smoothie" },
        { "NextCustomer", "Take the next order" },
        { "Market", "Explore the central market" },
        { "MarketJump", "Explore the central market" },
    }
do
    set("TutorialStage", pair[1])
    flush()
    check(text(first, "Objective") == pair[2] and not list:FindFirstChild("Task2"), pair[1])
end
local toggle = list:FindFirstChild("ToggleTasks")
toggle.Activated:Fire()
check(not first.Visible, "collapse hides objectives")
set("TutorialStage", "Complete")
set("TasksTutorialComplete", true)
set("TasksServeThreshold", 3)
set("TasksServeTotal", 2)
set("TasksServeReward", 9000)
flush()
local second = list:FindFirstChild("Task2")
check(
    not second.Visible and text(second, "Progress") == "(4/10)" and text(second, "Reward") == "Reward $2,500",
    "plain theft reward after completion"
)
check(not first.Visible and text(first, "Objective") == "Serve Customers", "completion updates hidden task")
toggle.Activated:Fire()
check(
    first.Visible and text(first, "Progress") == "(2/3)" and text(first, "Reward") == "Reward $9,000",
    "expand shows latest server milestone"
)
set("TasksServeTotal", 3)
set("TasksServeThreshold", 10)
set("TasksServeReward", 28000)
set("TasksStealProgress", 0)
set("TasksStealReward", 4150)
flush()
check(
    text(first, "Progress") == "(3/10)" and text(first, "Reward") == "Reward $28,000",
    "cumulative threshold advances"
)
check(
    text(second, "Progress") == "(0/10)" and text(second, "Reward") == "Reward $4,150",
    "repeatable theft resets separately"
)
for _, pair in
    {
        { "BuyRow", "Purchase a farm row" },
        { "Plant", "Plant an ingredient" },
        { "Harvest", "Harvest your ingredients" },
    }
do
    set("FarmTutorialStage", pair[1])
    flush()
    check(text(first, "Objective") == pair[2] and text(first, "Reward") == "", "farm guidance without extra cash")
    check(
        text(second, "Objective") == "Serve Customers"
            and text(list:FindFirstChild("Task3"), "Objective") == "Steal Ingredients",
        "farm preserves repeatable tasks"
    )
end
local desktop = instance("Frame")
desktop.Name = "Be a Blender! Desktop"
desktop.Parent = playerGui
local old = instance("Frame")
old.Name, old.Parent, old.Visible = "TaskList", desktop, true
playerGui.DescendantAdded:Fire(old)
check(not old.Visible and screen.Enabled, "late legacy artwork suppressed")
local unrelated = instance("Frame")
unrelated.Name, unrelated.Parent, unrelated.Visible = "TaskList", playerGui, true
playerGui.DescendantAdded:Fire(unrelated)
check(unrelated.Visible, "unrelated task frames left alone")
for _, size in { vec(390, 844, 0), vec(844, 390, 0), vec(1920, 1080, 0) } do
    screen.AbsoluteSize = size
    screen:GetPropertyChangedSignal("AbsoluteSize"):Fire()
    local scale = list:FindFirstChildOfClass("UIScale").Scale
    check(
        list.Size.X.Offset * scale + 12 <= size.X and list.Size.Y.Offset * scale + 8 < size.Y * 0.4,
        "fits above right menu"
    )
end
set("FarmTutorialStage", "Done")
flush()
check(not list:FindFirstChild("Task3") and text(first, "Objective") == "Serve Customers", "farm row retires")
local accept = loadModule("CashRewardState").New()
check(
    accept("TaskReward", 42, { BlendId = "task-1", Payout = 5000 }, 42),
    "standalone task payment reuses existing flying cash acceptance"
)
check(
    not accept("TaskReward", 42, { BlendId = "task-1", Payout = 5000 }, 42),
    "standalone feedback shares duplicate protection"
)
