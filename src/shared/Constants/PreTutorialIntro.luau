--!strict
-- Each row holds for Seconds. Repeat a panel number to replace its art in place.
-- Remove the optional Text fields once lettering is baked into the images.
type Beat = { Panel: number, Image: string, Seconds: number, Text: string? }
local comic: { Beat } = {
    { Panel = 1, Image = "rbxassetid://112617912795291", Seconds = 0.7 },
    { Panel = 1, Image = "rbxassetid://112617912795291", Seconds = 1.1, Text = "One last snack..." },
    { Panel = 2, Image = "rbxassetid://122284146591659", Seconds = 0.65 },
    { Panel = 2, Image = "rbxassetid://122284146591659", Seconds = 1.1, Text = "PAYMENT DECLINED" },
    { Panel = 3, Image = "rbxassetid://108414816898275", Seconds = 0.85 },
    { Panel = 3, Image = "rbxassetid://108414816898275", Seconds = 1.5, Text = "I'll work it off!" },
}

local DROP_AT = 0
for _, beat in comic do
    DROP_AT += beat.Seconds
end
local LAND_AT = DROP_AT + 4.5

local TURN_AT = LAND_AT + 0.32
local PAN_AT = TURN_AT + 1.65
local REVEAL_AT = PAN_AT + 0.85
local ZOOM_AT = REVEAL_AT + 1.95

local Intro = {
    StartAttribute = "PreTutorialIntroStart",
    OriginAttribute = "PreTutorialIntroOrigin",
    LandingAttribute = "PreTutorialIntroLanding",
    AttachmentName = "PreTutorialDropOrigin",
    FallbackHeight = 360,
    MarkerLift = 180,
    LeadSeconds = 0.9,
    Comic = comic,
    DropAt = DROP_AT,
    LandAt = LAND_AT,
    TurnAt = TURN_AT,
    PanAt = PAN_AT,
    RevealAt = REVEAL_AT,
    PunchlineAt = REVEAL_AT + 0.18,
    ZoomAt = ZOOM_AT,
    FinishAt = ZOOM_AT + 1.05,
    WindSoundId = "rbxasset://sounds/action_falling.ogg",
    RevealSoundId = "rbxasset://sounds/electronicpingshort.wav",
    GameplayJingleId = "", -- Set to the uploaded SmoothieStart audio URI.
    GraphemesPerSecond = 29,
    FallCaption = "Guess I'll be working my way back up...",
    LandingCaption = "And I'm making smoothies??",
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
