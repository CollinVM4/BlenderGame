--!strict
local Money = require(game:GetService("ReplicatedStorage").Shared.MoneyFormat)
local Registry = require(script.Parent.UIRegistry)
local Gui = {}

local WIDTH, HEADER, ROW = 348, 46, 54
local GUIDANCE_HEIGHT = 34
local WHITE = Color3.new(1, 1, 1)
local GREEN = Color3.fromRGB(98, 255, 79)
local INK = Color3.fromRGB(19, 16, 24)

type Entry = { title: string, progress: string, reward: string }
type Row = { frame: Frame, title: TextLabel, progress: TextLabel, reward: TextLabel }

local tutorialTitles: { [string]: string } = {
    ClaimPlot = "Claim a plot",
    Counter = "Make your first smoothie",
    Order = "Make your first smoothie",
    Stash = "Make your first smoothie",
    Ladder = "Make your first smoothie",
    Blender = "Make your first smoothie",
    Turbine = "Make your first smoothie",
    Dispenser = "Make your first smoothie",
    Serve = "Serve your first smoothie",
    Upgrades = "Check out upgrades",
    NextCustomer = "Take the next order",
    NextCustomerRead = "Read the next order",
    Market = "Explore the central market",
    MarketJump = "Explore the central market",
}
local farmTitles: { [string]: string } = {
    BuyRow = "Purchase a farm row",
    Plant = "Plant an ingredient",
    Harvest = "Harvest your ingredients",
}

-- A row appears only when its authoritative values have replicated.
function Gui.Entries(player: Player): { Entry }
    local entries: { Entry } = {}
    local function add(title: string, rewardKey: string, countKey: string?, goalKey: string?, prefix: string?)
        local reward = tonumber(player:GetAttribute(rewardKey))
        if not reward then
            return
        end
        local progress = ""
        if countKey and goalKey then
            local count = tonumber(player:GetAttribute(countKey))
            local goal = tonumber(player:GetAttribute(goalKey))
            if not count or not goal or goal <= 0 then
                return
            end
            progress = "(" .. count .. "/" .. goal .. ")"
        end
        table.insert(entries, {
            title = title,
            progress = progress,
            reward = (prefix or "Reward ") .. Money.Full(math.floor(reward)),
        })
    end
    local complete = player:GetAttribute("TasksTutorialComplete")
    if complete == nil then
        return entries
    end
    if not complete then
        local title = tutorialTitles[tostring(player:GetAttribute("TutorialStage"))]
        if title then
            add(title, "TasksTutorialReward", nil, nil, "Tutorial reward ")
        end
        return entries
    end
    local farm = farmTitles[tostring(player:GetAttribute("FarmTutorialStage"))]
    if farm then
        table.insert(entries, { title = farm, progress = "", reward = "" })
    end
    add("Serve Customers", "TasksServeReward", "TasksServeTotal", "TasksServeThreshold")
    add("Steal Ingredients", "TasksStealReward", "TasksStealProgress", "TasksStealTarget")
    return entries
end

-- Older exports include baked image labels in the top-right corner.
function Gui.HideLegacy(obj: Instance)
    if not obj:IsA("GuiObject") then
        return
    end
    if obj.Name == "TaskList" and obj.Parent == Registry.ContentOf(obj) then
        obj.Visible = false
    elseif Registry.PanelId(obj) == "Tasks" then
        obj.Visible = false
    end
end

local function label(
    parent: GuiObject,
    name: string,
    x: number,
    y: number,
    width: number,
    height: number,
    color: Color3
): TextLabel
    local text = Instance.new("TextLabel")
    text.Name = name
    text.Text = ""
    text.BackgroundTransparency = 1
    text.Position = UDim2.fromOffset(x, y)
    text.Size = UDim2.fromOffset(width, height)
    text.Font = Enum.Font.FredokaOne
    text.TextScaled = true
    text.TextXAlignment = Enum.TextXAlignment.Left
    text.TextColor3 = color
    local stroke = Instance.new("UIStroke")
    stroke.Color = INK
    stroke.Thickness = if height > 30 then 3 else 2
    stroke.Parent = text
    text.Parent = parent
    return text
end

local function newRow(parent: Frame, index: number): Row
    local frame = Instance.new("Frame")
    frame.Name = "Task" .. index
    frame.BackgroundTransparency = 1
    frame.Parent = parent
    local progress = label(frame, "Progress", 222, 0, 126, 27, WHITE)
    progress.TextXAlignment = Enum.TextXAlignment.Right
    return {
        frame = frame,
        title = label(frame, "Objective", 0, 0, 216, 27, WHITE),
        progress = progress,
        reward = label(frame, "Reward", 0, 27, WIDTH, 21, GREEN),
    }
end

function Gui.Create(playerGui: PlayerGui): ({ Entry }) -> ()
    local screen = Instance.new("ScreenGui")
    screen.Name = "SessionTasks"
    screen.ResetOnSpawn = false
    screen.DisplayOrder = -1
    screen.Enabled = false
    local list = Instance.new("Frame")
    list.Name = "Objectives"
    list.AnchorPoint = Vector2.new(1, 0)
    list.BackgroundTransparency = 1
    list.Parent = screen
    local scale = Instance.new("UIScale")
    scale.Parent = list
    local rows: { Row } = {}
    local expanded = true
    local header = Instance.new("TextButton")
    header.Name = "ToggleTasks"
    header.Text = ""
    header.BackgroundTransparency = 1
    header.Size = UDim2.fromOffset(WIDTH, HEADER)
    header.Parent = list
    label(header, "Title", 0, 0, 240, 39, WHITE).Text = "Task List"
    local indicator = label(header, "Toggle", 306, 0, 42, 36, WHITE)
    indicator.TextXAlignment = Enum.TextXAlignment.Right

    local function layout()
        local size = screen.AbsoluteSize
        local narrow = size.X < 640 and size.Y > size.X
        local width = if narrow then size.X * 0.54 else size.X * 0.30
        scale.Scale = math.clamp(
            math.min(width / WIDTH, size.Y * 0.28 / (HEADER + ROW * 2 + (if #rows > 2 then GUIDANCE_HEIGHT else 0))),
            0.4,
            1.15
        )
        list.Position = UDim2.new(1, -12, if narrow then 0.115 else 0, 8)
    end
    local function showRows()
        indicator.Text = if expanded then "−" else "+"
        local y = HEADER
        for _, row in rows do
            row.frame.Visible = expanded
            row.frame.Position = UDim2.fromOffset(0, y)
            local height = if row.reward.Text == "" then GUIDANCE_HEIGHT else ROW
            row.frame.Size = UDim2.fromOffset(WIDTH, height)
            y += height
        end
        list.Size = UDim2.fromOffset(WIDTH, if expanded then y else HEADER)
    end
    header.Activated:Connect(function()
        expanded = not expanded
        showRows()
    end)
    screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
    screen.Parent = playerGui
    layout()
    return function(entries: { Entry })
        for i = #rows, #entries + 1, -1 do
            rows[i].frame:Destroy()
            table.remove(rows, i)
        end
        for i, entry in entries do
            local row = rows[i] or newRow(list, i)
            rows[i] = row
            row.title.Size = UDim2.fromOffset(if entry.progress == "" then WIDTH else 216, 27)
            row.title.Text = entry.title
            row.progress.Text = entry.progress
            row.reward.Text = entry.reward
        end
        layout()
        showRows()
        screen.Enabled = #entries > 0
    end
end
return Gui
