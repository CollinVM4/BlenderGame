# Pre-tutorial intro

The scene plays on the first unclaimed character of a session when the player's tutorial is incomplete. A server-timed descent ends at the existing tutorial spawn and starts the normal Claim Plot tutorial after the final line. The two editable lines live in `src/shared/Constants/PreTutorialIntro.luau`. The first types out during the descent and the second starts on touchdown.

## Studio placement

- For each plot, add an Attachment named `PreTutorialDropOrigin` under `PlotIdentity` or one of its BaseParts. Place it in clear air above the corresponding `PlayerSpawnOrigin`. The animation uses the sky attachment's world position and the landing attachment's facing.
- For a shared entrance, put the same named Attachment under a BasePart in `Workspace.PreTutorialIntro`. Keep the paths from that point to the plots clear. A plot-specific attachment takes priority. With no valid attachment, the drop begins 180 studs above the landing position.
- Set the boolean Workspace attribute `DisablePreTutorialIntro` to true to bypass the scene for Studio iteration.

The typewriter and landing music use Roblox Creator Store audio. The impact reuses the game's existing plop. Check sound playback in the published experience and adjust the sound IDs in the shared config as needed.

## Studio checks

Use Play and Start Server with two clients. Verify the ground becomes visible during the descent, camera and streaks settle on impact, the typewriter and music are audible, and the Claim Plot hint appears after the punchline. Test without an attachment, reset during the drop, and respawn after claiming a plot. Check subtitle wrapping and the camera handoff in portrait and with a controller.
