--!strict
local HelperButton = {}

local function matches(button: GuiButton): boolean
    local role = button:GetAttribute("BlenderUI")
    if
        role == "Toggle:Helpers"
        or role == "Toggle:Pets"
        or button.Name == "HelpersButton"
        or button.Name == "PetsButton"
    then
        return true
    end
    -- Framewisp strips the button and animation suffixes on export.
    if button.Name ~= "Pet" and button.Name ~= "Pet_button_smooth" then
        return false
    end
    local parent = button.Parent
    return parent ~= nil and (parent.Name == "LeftMenu" or parent:GetAttribute("BlenderUI") == "LeftMenu")
end

function HelperButton.Attach(gui: Instance, fallback: GuiButton, toggle: () -> ())
    local imported: { [GuiButton]: RBXScriptConnection } = {}
    local function bind(obj: Instance)
        if obj:IsA("GuiButton") and not imported[obj] and matches(obj) then
            imported[obj] = obj.Activated:Connect(function()
                if obj:IsDescendantOf(gui) then
                    toggle()
                end
            end)
            fallback.Visible = false
        end
    end
    gui.DescendantAdded:Connect(bind)
    gui.DescendantRemoving:Connect(function(obj)
        if obj:IsA("GuiButton") and imported[obj] then
            imported[obj]:Disconnect()
            imported[obj] = nil
            fallback.Visible = next(imported) == nil
        end
    end)
    for _, obj in gui:GetDescendants() do
        bind(obj)
    end
end

return HelperButton
