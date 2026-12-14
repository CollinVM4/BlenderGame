--!strict
local Pets = {}
Pets.PassId = 0 -- Optional permanent Storage Muncher unlock (tier 1 only).
Pets.Tiers = {
    { Cost = 2500, Slots = 3, Speed = 0, Description = "3 storage slots" },
    { Cost = 15000, Slots = 4, Speed = 5, Description = "4 slots  •  +5% speed when full" },
    { Cost = 45000, Slots = 5, Speed = 10, Description = "5 slots  •  +10% speed when full" },
    { Cost = 100000, Slots = 6, Speed = 10, Description = "6 slots  •  +10% speed at any load" },
}
function Pets.Bonus(tier: number, count: number): number
    local row = Pets.Tiers[tier]
    return if row and (tier == 4 or count >= row.Slots) then row.Speed else 0
end
return Pets
