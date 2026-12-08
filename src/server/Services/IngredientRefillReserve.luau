--!strict
-- Each removed pickup starts one cooldown. The marker can show one world item
-- whenever at least one charge is ready.
local Economy = require(game:GetService("ReplicatedStorage").Shared.Constants.Economy)

local Reserve = {}

export type Cooldown = { StartedAt: number, Duration: number }
export type State = { Capacity: number, Cooldowns: { Cooldown } }

function Reserve.New(rarity: string?, minimumDuration: number): State
    local fastCommon = (rarity == nil or rarity == "Common") and minimumDuration <= Economy.FastCommonRefillMaxSeconds
    return { Capacity = if fastCommon then 1 else Economy.WorldSpawnCharges, Cooldowns = {} }
end

function Reserve.Spend(state: State, now: number, duration: number): Cooldown?
    local cooldowns = state.Cooldowns
    for index = #cooldowns, 1, -1 do
        local cooldown = cooldowns[index]
        if cooldown.StartedAt + cooldown.Duration <= now then
            table.remove(cooldowns, index)
        end
    end

    table.insert(cooldowns, { StartedAt = now, Duration = duration })
    if #cooldowns < state.Capacity then
        return nil
    end

    local earliest = cooldowns[1]
    for _, cooldown in cooldowns do
        if cooldown.StartedAt + cooldown.Duration < earliest.StartedAt + earliest.Duration then
            earliest = cooldown
        end
    end
    return earliest
end

return Reserve
