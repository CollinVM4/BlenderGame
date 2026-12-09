--!strict
local Origin = {}

function Origin.ShouldDisplay(marker: BasePart): boolean
    local id = marker:GetAttribute("IngredientId")
    if id == "Apple" or id == "Green_Apple" then
        local current: Instance? = marker
        while current and current ~= workspace do
            local normalized = current.Name:lower():gsub("[^%w]", "")
            if normalized:match("^bunoidspawner%d*$") then
                return false
            end
            current = current.Parent
        end
    end
    return true
end

function Origin.Resolve(marker: BasePart): (Instance, Vector3)
    local attachment = marker:FindFirstChild("RespawnTimerAttachment")
    if attachment and attachment:IsA("Attachment") then
        return attachment, Vector3.zero
    end

    -- Project the rotated part's half extents onto world Y to clear its highest point.
    local cf, size = marker.CFrame, marker.Size
    local halfHeight = (
        math.abs(cf.RightVector.Y) * size.X
        + math.abs(cf.UpVector.Y) * size.Y
        + math.abs(cf.LookVector.Y) * size.Z
    ) / 2
    return marker, Vector3.new(0, halfHeight + 3, 0)
end

return Origin
