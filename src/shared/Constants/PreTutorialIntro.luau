--!strict
local LAND_AT = 3.4

local Intro = {
    StartAttribute = "PreTutorialIntroStart",
    OriginAttribute = "PreTutorialIntroOrigin",
    LandingAttribute = "PreTutorialIntroLanding",
    AttachmentName = "PreTutorialDropOrigin",
    FallbackHeight = 180,
    LeadSeconds = 0.9,
    DropAt = 0.65,
    LandAt = LAND_AT,
    FinishAt = 5.25,
    GraphemesPerSecond = 29,
    TypewriterId = "rbxassetid://9120299506",
    LandingId = "rbxassetid://82560925076544",
    MusicId = "rbxassetid://1842265765",
    Beats = {
        { At = 0.10, Text = "I spent my last dollar on a hot dog." },
        { At = LAND_AT, Text = "Guess I'm selling smoothies." },
    },
}

function Intro.DropProgress(elapsed: number): number
    return math.clamp((elapsed - Intro.DropAt) / (Intro.LandAt - Intro.DropAt), 0, 1)
end

function Intro.RootFrame(origin: Vector3, landing: CFrame, elapsed: number): CFrame
    local progress = Intro.DropProgress(elapsed)
    local lean = math.sin(progress * math.pi)
    return CFrame.new(origin:Lerp(landing.Position, progress ^ 1.8))
        * landing.Rotation
        * CFrame.Angles(math.rad(-24) * lean, 0, math.rad(12) * lean)
end

return Intro
