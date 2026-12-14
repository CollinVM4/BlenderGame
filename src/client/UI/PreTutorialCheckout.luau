--!strict
local Intro = require(game:GetService("ReplicatedStorage").Shared.Constants.PreTutorialIntro)
local Checkout = Intro.Checkout

local View = {}
local ink = Color3.fromRGB(24, 20, 39)
local cream = Color3.fromRGB(255, 241, 212)
local gold = Color3.fromRGB(255, 198, 100)
local blue = Color3.fromRGB(60, 96, 227)
local white = Color3.fromRGB(255, 255, 255)
local font = Font.fromEnum(Enum.Font.FredokaOne)

local function box(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3, radius: number): Frame
    local frame = Instance.new("Frame")
    frame.Name, frame.Position, frame.Size = name, position, size
    frame.BackgroundColor3, frame.BorderSizePixel = color, 0
    if radius > 0 then
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(radius, 0)
        corner.Parent = frame
    end
    frame.Parent = parent
    return frame
end

local function label(
    parent: Instance,
    name: string,
    copy: string,
    position: UDim2,
    size: UDim2,
    color: Color3
): TextLabel
    local text = Instance.new("TextLabel")
    text.Name, text.Text, text.FontFace = name, copy, font
    text.Position, text.Size = position, size
    text.BackgroundTransparency, text.TextColor3 = 1, color
    text.TextScaled, text.TextWrapped = true, true
    text.Parent = parent
    return text
end

local function artwork(parent: Instance, uri: string): ImageLabel?
    if uri == "" then
        return nil
    end
    local image = Instance.new("ImageLabel")
    image.Name, image.Image = "Artwork", uri
    image.Size, image.BackgroundTransparency = UDim2.fromScale(1, 1), 1
    image.Parent = parent
    return image
end

local function pop(elapsed: number, at: number): number
    local alpha = math.clamp((elapsed - at) / 0.2, 0, 1)
    return 1 - (1 - alpha) ^ 3 + 0.12 * math.sin(alpha * math.pi)
end

function View.Create(parent: ScreenGui)
    local overlay = box(parent, "Checkout", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), ink, 0)
    overlay.ZIndex, overlay.Active = 10, true
    local scene = box(overlay, "Panel", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.94, 0.9), cream, 0.04)
    scene.AnchorPoint, scene.ClipsDescendants = Vector2.new(0.5, 0.5), true
    local aspect = Instance.new("UIAspectRatioConstraint")
    aspect.AspectRatio = 1.4
    aspect.Parent = scene
    if not artwork(scene, Checkout.Artwork.Backdrop) then
        box(scene, "Floor", UDim2.fromScale(0, 0.75), UDim2.fromScale(1, 0.25), Color3.fromRGB(235, 210, 175), 0)
    end

    local portal = box(scene, "Portal", UDim2.fromScale(0.26, 0.8), UDim2.fromScale(0.48, 0.21), ink, 0.5)
    portal.AnchorPoint = Vector2.new(0.5, 0.5)
    if artwork(portal, Checkout.Artwork.Portal) then
        portal.BackgroundTransparency = 1
    else
        box(portal, "Rim", UDim2.fromScale(0.07, 0.16), UDim2.fromScale(0.86, 0.68), Color3.fromRGB(111, 66, 170), 0.5)
        box(portal, "Center", UDim2.fromScale(0.18, 0.27), UDim2.fromScale(0.64, 0.46), ink, 0.5)
    end

    local avatar = box(scene, "Avatar", UDim2.fromScale(0.26, 0.77), UDim2.fromScale(0.32, 0.61), ink, 0)
    avatar.AnchorPoint, avatar.BackgroundTransparency = Vector2.new(0.5, 1), 1
    local avatarScale = Instance.new("UIScale")
    avatarScale.Parent = avatar
    local expression: TextLabel? = nil
    if not artwork(avatar, Checkout.Artwork.Avatar) then
        box(avatar, "Legs", UDim2.fromScale(0.25, 0.71), UDim2.fromScale(0.52, 0.29), ink, 0.12)
        box(avatar, "Shirt", UDim2.fromScale(0.09, 0.39), UDim2.fromScale(0.82, 0.41), blue, 0.12)
        local face = box(avatar, "Head", UDim2.fromScale(0.24, 0), UDim2.fromScale(0.52, 0.46), gold, 0.18)
        expression =
            label(face, "Expression", "•︵•", UDim2.fromScale(0.06, 0.15), UDim2.fromScale(0.88, 0.7), ink)
    end

    local phone = box(scene, "Phone", UDim2.fromScale(0.72, 0.5), UDim2.fromScale(0.44, 0.83), ink, 0.11)
    phone.AnchorPoint = Vector2.new(0.5, 0.5)
    local phoneScale = Instance.new("UIScale")
    phoneScale.Parent = phone
    if artwork(phone, Checkout.Artwork.Phone) then
        phone.BackgroundTransparency = 1
    end
    local screen = box(phone, "CheckoutScreen", UDim2.fromScale(0.075, 0.065), UDim2.fromScale(0.85, 0.87), white, 0.07)
    label(screen, "App", "BLOXDASH", UDim2.fromScale(0.09, 0.06), UDim2.fromScale(0.82, 0.16), ink)
    label(screen, "Order", "Hot dog   $4.00", UDim2.fromScale(0.07, 0.26), UDim2.fromScale(0.86, 0.14), ink)
    local status = label(
        screen,
        "Status",
        "CARD DECLINED",
        UDim2.fromScale(0.06, 0.44),
        UDim2.fromScale(0.88, 0.15),
        Color3.fromRGB(172, 26, 48)
    )
    local offer = box(screen, "Blarna", UDim2.fromScale(0.07, 0.63), UDim2.fromScale(0.86, 0.22), blue, 0.18)
    local offerScale = Instance.new("UIScale")
    offerScale.Parent = offer
    label(offer, "Rate", "BLARNA\n$0.67/month", UDim2.fromScale(0.07, 0.08), UDim2.fromScale(0.86, 0.84), white)
    local terms =
        label(screen, "FinePrint", "Terms & Conditions", UDim2.fromScale(0.08, 0.88), UDim2.fromScale(0.84, 0.08), ink)
    local thought =
        label(scene, "Thought", "Oh. Monthly payments.", UDim2.fromScale(0.045, 0.83), UDim2.fromScale(0.43, 0.14), ink)
    local tap = box(phone, "Tap", UDim2.fromScale(0.67, 0.7), UDim2.fromScale(0.18, 0.12), gold, 0.5)
    tap.AnchorPoint = Vector2.new(0.5, 0.5)

    local graphemes = 0
    for _ in utf8.graphemes(thought.Text) do
        graphemes += 1
    end

    return function(elapsed: number): boolean
        overlay.Visible = elapsed < Intro.DropAt
        if not overlay.Visible then
            return false
        end

        local declined = elapsed >= Checkout.DeclinedAt
        local financing = elapsed >= Checkout.FinancingAt
        local confirmed = elapsed >= Checkout.ConfirmedAt
        status.Visible = declined
        status.Text = if confirmed then "ORDER CONFIRMED" else "CARD DECLINED"
        status.TextColor3 = if confirmed then Color3.fromRGB(19, 118, 61) else Color3.fromRGB(172, 26, 48)
        offer.Visible = financing and not confirmed
        offerScale.Scale = pop(elapsed, Checkout.FinancingAt)
        terms.Visible = offer.Visible
        tap.Visible = elapsed >= Checkout.TapAt and not confirmed
        thought.Visible = offer.Visible
        thought.MaxVisibleGraphemes =
            math.clamp(math.floor((elapsed - Checkout.FinancingAt) * Intro.GraphemesPerSecond), 0, graphemes)

        local opening = pop(elapsed, Checkout.PortalAt)
        portal.Visible = elapsed >= Checkout.PortalAt
        portal.Size = UDim2.fromScale(0.48 * opening, 0.21 * opening)
        local falling = math.clamp((elapsed - Checkout.SwallowAt) / (Intro.DropAt - Checkout.SwallowAt), 0, 1) ^ 2
        avatar.Position = UDim2.fromScale(0.26, 0.77 + 0.65 * falling)
        avatar.Rotation = 26 * falling
        avatarScale.Scale = 1 - 0.85 * falling
        phoneScale.Scale = 1 - 0.85 * falling
        phone.Position = UDim2.fromScale(0.72 - 0.35 * falling, 0.5 + 0.9 * falling)
        phone.Rotation = -28 * falling
        if expression then
            expression.Text = if portal.Visible then "•O•" elseif financing then "•ᴗ•" else "•︵•"
        end
        return thought.Visible and thought.MaxVisibleGraphemes < graphemes
    end
end

return View
