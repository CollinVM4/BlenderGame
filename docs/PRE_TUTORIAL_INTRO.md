# Pre-tutorial intro

Three full-screen scenes (hamburger, cash, noob) play one at a time. Six timed frames run for 5.9 seconds after the preload lead. The 4.5-second fall types “Guess I'll be working my way back up...” and touchdown types “And I'm making smoothies??” with the thud and dust puff. The landing caption gets 3.6 seconds including typing.

## Swapping the comic art

Edit the `comic` rows in `src/shared/Constants/PreTutorialIntro.luau`. Each row sets the panel number, Roblox image URI and hold duration in seconds. One visible image switches on schedule even if an asset is slow to load. The server and client calculate drop time from the sum of all holds.

For a reveal, export two images with identical dimensions and framing. Leave the detail white in the first export and draw it in the second. Put their IDs in consecutive rows with the same panel number, then remove the temporary `Text` field. For example, panel 2 holds the blank payment screen for 0.65 seconds and the declined message for 1.1 seconds. The placeholders reuse game art with temporary lettering. Art fills the screen edge to edge without stretching. Keep lettering and reveal details near the center since different screen shapes crop the sides or the top and bottom.

The owning client positions the avatar and camera together on each render frame. The server anchors at the origin, then places and releases the real character at the landing point. Other players see the authoritative spawn and landing positions.

## Studio placement

- For each plot, add an Attachment named `PreTutorialDropOrigin` under `PlotIdentity` or one of its BaseParts. Place it in clear air above the corresponding `PlayerSpawnOrigin`. The animation starts 180 studs above the sky attachment (MarkerLift) and uses the landing attachment's facing.
- For a shared entrance, put the same named Attachment under a BasePart in `Workspace.PreTutorialIntro`. A plot-specific attachment takes priority. With no valid attachment, the drop begins 360 studs above the landing position.
- Set the boolean Workspace attribute `DisablePreTutorialIntro` to true to bypass the sequence for Studio iteration.

Use Play and Start Server with two clients. Verify the avatar stays steady in frame at different frame rates, the camera releases after the landing caption, and the Claim Plot hint follows. Reset during the comic and during the fall to check cleanup.
