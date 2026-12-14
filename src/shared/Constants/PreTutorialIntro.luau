--!strict
local DROP_AT = 4.5
local LAND_AT = DROP_AT + 2.75

local Intro = {
    StartAttribute = "PreTutorialIntroStart",
    OriginAttribute = "PreTutorialIntroOrigin",
    LandingAttribute = "PreTutorialIntroLanding",
    AttachmentName = "PreTutorialDropOrigin",
    FallbackHeight = 180,
    LeadSeconds = 0.9,
    DropAt = DROP_AT,
    LandAt = LAND_AT,
    FinishAt = LAND_AT + 1.85,
    GraphemesPerSecond = 29,
    TypewriterId = "rbxassetid://9120299506",
    LandingId = "rbxassetid://82560925076544",
    MusicId = "rbxassetid://1842265765",
    Checkout = {
        DeclinedAt = 0.55,
        FinancingAt = 1.45,
        TapAt = 2.95,
        ConfirmedAt = 3.15,
        PortalAt = 3.65,
        SwallowAt = 3.95,
        DeclineId = "rbxassetid://126967734395019",
        TapId = "rbxassetid://129082045299062",
        ConfirmId = "rbxassetid://76556910414303",
        Artwork = {
            Backdrop = "",
            Avatar = "",
            Phone = "",
            Portal = "",
        },
    },
    Beats = {
        { At = DROP_AT + 0.10, Text = "ALWAYS READ THE TERMS & CONDITIONS!" },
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
