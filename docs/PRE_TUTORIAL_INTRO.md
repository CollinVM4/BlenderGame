# Pre-tutorial intro

Four full-screen scenes play one at a time. Seven timed frames run for 5.9 seconds after the preload lead. The fall types “Guess I'll be working my way back up...” and touchdown types “I have to make smoothies!?” with the thud and dust puff.

## Swapping the comic art

Edit the `comic` rows in `src/shared/Constants/PreTutorialIntro.luau`. Each row sets the panel (1–4), Roblox image URI and hold duration in seconds. Each frame replaces the previous one when loaded. Delete the panel 4 rows for three scenes. The server and client calculate drop time from the sum of all holds.

For a reveal, export two images with identical dimensions and framing. Leave the detail white in the first export and draw it in the second. Put their IDs in consecutive rows with the same panel number, then remove the temporary `Text` field. For example, panel 2 holds the blank payment screen for 0.65 seconds and the declined message for 1.1 seconds. The placeholders reuse game art with temporary lettering. Art fills the screen edge to edge without stretching. Keep lettering and reveal details near the center since different screen shapes crop the sides or the top and bottom.

The owning client positions the avatar and camera together on each render frame. The server anchors at the origin, then places and releases the real character at the landing point. Other players see the authoritative spawn and landing positions.

## Studio placement

- For each plot, add an Attachment named `PreTutorialDropOrigin` under `PlotIdentity` or one of its BaseParts. Place it in clear air above the corresponding `PlayerSpawnOrigin`. The animation uses the sky attachment's world position and the landing attachment's facing.
- For a shared entrance, put the same named Attachment under a BasePart in `Workspace.PreTutorialIntro`. A plot-specific attachment takes priority. With no valid attachment, the drop begins 180 studs above the landing position.
- Set the boolean Workspace attribute `DisablePreTutorialIntro` to true to bypass the sequence for Studio iteration.

Use Play and Start Server with two clients. Verify the avatar stays steady in frame at different frame rates, the camera releases after the landing caption, and the Claim Plot hint follows. Reset during the comic and during the fall to check cleanup.
