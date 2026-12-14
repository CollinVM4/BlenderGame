--!strict
local DROP_AT = 0.65
local LAND_AT = DROP_AT + 2.75

local Intro = {
    StartAttribute = "PreTutorialIntroStart",
    OriginAttribute = "PreTutorialIntroOrigin",
    LandingAttribute = "PreTutorialIntroLanding",
    AttachmentName = "PreTutorialDropOrigin",
    FallbackHeight = 180,
    LeadSeconds = 0.9,
    OpeningImageId = "",
    DropAt = DROP_AT,
    LandAt = LAND_AT,
    FinishAt = LAND_AT + 1.85,
    GraphemesPerSecond = 29,
    FallCaption = "ALWAYS READ THE TERMS & CONDITIONS!",
    LandingCaption = "Guess I'm selling smoothies.",
    LandingSoundId = "rbxassetid://82560925076544",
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
