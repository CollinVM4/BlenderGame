--!strict
-- Each row holds for Seconds. Repeat a panel number to replace its art in place.
-- Remove the optional Text fields once lettering is baked into the images.
type Beat = { Panel: number, Image: string, Seconds: number, Text: string? }
local comic: { Beat } = {
    { Panel = 1, Image = "rbxassetid://112617912795291", Seconds = 1.1, Text = "One last snack..." },
    { Panel = 2, Image = "rbxassetid://122284146591659", Seconds = 0.65 },
    { Panel = 2, Image = "rbxassetid://122284146591659", Seconds = 1.1, Text = "PAYMENT DECLINED" },
    { Panel = 3, Image = "rbxassetid://108414816898275", Seconds = 0.55 },
    { Panel = 3, Image = "rbxassetid://108414816898275", Seconds = 1.0, Text = "I'll work it off!" },
    { Panel = 4, Image = "rbxassetid://106569294229540", Seconds = 0.55 },
    { Panel = 4, Image = "rbxassetid://106569294229540", Seconds = 0.95, Text = "WAIT... WHERE?!" },
}

local DROP_AT = 0
for _, beat in comic do
    DROP_AT += beat.Seconds
end
local LAND_AT = DROP_AT + 2.75

local Intro = {
    StartAttribute = "PreTutorialIntroStart",
    OriginAttribute = "PreTutorialIntroOrigin",
    LandingAttribute = "PreTutorialIntroLanding",
    AttachmentName = "PreTutorialDropOrigin",
    FallbackHeight = 180,
    LeadSeconds = 0.9,
    Comic = comic,
    DropAt = DROP_AT,
    LandAt = LAND_AT,
    FinishAt = LAND_AT + 1.85,
    GraphemesPerSecond = 29,
    FallCaption = "Guess I'll be working my way back up...",
    LandingCaption = "I have to make smoothies!?",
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
