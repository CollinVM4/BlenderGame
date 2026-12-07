--!strict
-- Each removed pickup starts one cooldown. The marker can show one world item
-- whenever at least one charge is ready.
local Economy = require(game:GetService("ReplicatedStorage").Shared.Constants.Economy)

local Reserve = {}

export type Cooldown = { StartedAt: number, Duration: number }
export type State = { Cooldown }

function Reserve.Spend(state: State, now: number, duration: number): Cooldown?
    for index = #state, 1, -1 do
        local cooldown = state[index]
        if cooldown.StartedAt + cooldown.Duration <= now then
            table.remove(state, index)
        end
    end

    table.insert(state, { StartedAt = now, Duration = duration })
    if #state < Economy.WorldSpawnCharges then
        return nil
    end

    local earliest = state[1]
    for _, cooldown in state do
        if cooldown.StartedAt + cooldown.Duration < earliest.StartedAt + earliest.Duration then
            earliest = cooldown
        end
    end
    return earliest
end

return Reserve
