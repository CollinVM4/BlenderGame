# Pre-tutorial intro

First arrival shows a short blank placeholder, then the character drops in from the sky. “ALWAYS READ THE TERMS & CONDITIONS!” types out during the fall. “Guess I’m selling smoothies.” starts at touchdown, then the normal tutorial takes over. Wind streaks appear during the drop. A dust puff and a single thud mark touchdown. The opening card and captions are silent.

The placeholder lives in the intro overlay. Set `OpeningImageId` in `src/shared/Constants/PreTutorialIntro.luau` to preview an image in that slot. The full illustrated sequence can be added there when the artwork is ready.

The owning client positions the avatar and camera together on each render frame. The server anchors at the origin, then places and releases the real character at the landing point. Other players see the authoritative spawn and landing positions.

## Studio placement

- For each plot, add an Attachment named `PreTutorialDropOrigin` under `PlotIdentity` or one of its BaseParts. Place it in clear air above the corresponding `PlayerSpawnOrigin`. The animation uses the sky attachment's world position and the landing attachment's facing.
- For a shared entrance, put the same named Attachment under a BasePart in `Workspace.PreTutorialIntro`. A plot-specific attachment takes priority. With no valid attachment, the drop begins 180 studs above the landing position.
- Set the boolean Workspace attribute `DisablePreTutorialIntro` to true to bypass the sequence for Studio iteration.

Use Play and Start Server with two clients. Verify the avatar stays steady in frame at different frame rates, the camera releases at touchdown, and the Claim Plot hint follows. Reset during the placeholder and during the fall to check cleanup.
