--!strict
local HttpService = game:GetService("HttpService")
local Invite = {}
local BONUS = 20000
local DAILY_LIMIT = 3
local authority: any
local event: RemoteEvent
local offers: { [Player]: { session: string, data: string } } = {}

function Invite.Init(services: any)
    authority = services.TycoonService
    event = Instance.new("RemoteEvent")
    event.Name = "StandInvite"
    event.Parent = game:GetService("ReplicatedStorage").Shared.Events
end

function Invite.RemovePlayer(player: Player)
    offers[player] = nil
end

function Invite.Offer(player: Player, session: string)
    if offers[player] or authority.GetSessionOwner(session) ~= player then
        return
    end
    local plot = authority.GetPlot(player)
    if not plot or plot:GetAttribute("TeammateUserId") or plot:GetAttribute("JoinMode") == "Closed" then
        return
    end
    -- Only this owner receives the ticket. A follow or a bare user ID can route but cannot pay.
    local data = "stand:" .. tostring(player.UserId) .. ":" .. HttpService:GenerateGUID(false)
    offers[player] = { session = session, data = data }
    event:FireClient(player, plot, session, data)
end

-- Called only after a verified friend passes RequestJoin. Never block character placement on storage.
function Invite.Joined(owner: Player, guest: Player, launchData: string?)
    local offer = offers[owner]
    if not offer or launchData ~= offer.data or guest == owner then
        return
    end
    local function stillTogether(): boolean
        return offers[owner] == offer
            and authority.GetSessionOwner(offer.session) == owner
            and authority.GetSessionId(guest) == offer.session
    end
    task.defer(function()
        if not stillTogether() then
            return
        end
        local id = tostring(guest.UserId)
        local day = math.floor(os.time() / 86400)
        local ok, saved = pcall(function()
            local store = game:GetService("DataStoreService"):GetDataStore("StandInviteRewards_v1")
            return store:UpdateAsync(tostring(owner.UserId), function(previous: any)
                local ledger = previous or { friends = {} }
                if not stillTogether() or ledger.friends[id] then
                    return nil
                end
                if ledger.day ~= day then
                    ledger.day, ledger.count = day, 0
                end
                if ledger.count >= DAILY_LIMIT then
                    return nil
                end
                ledger.friends[id] = true
                ledger.count += 1
                return ledger
            end)
        end)
        if not ok then
            warn("Stand invite reward unavailable", saved)
        elseif saved and stillTogether() then
            authority.AddCash(owner, BONUS)
        end
    end)
end

return Invite
