# Pre-tutorial intro

The scene plays on the first unclaimed character of a session when the player's tutorial is incomplete. A timed BloxDash checkout comic plays before the existing sky drop. The tutorial starts after the landing line.

| Time (seconds) | Beat |
| --- | --- |
| 0.00 | Hot dog checkout |
| 0.55 | Card declined |
| 1.45 | Blarna offer appears and “Oh. Monthly payments.” types in |
| 2.95 | The tap pops in |
| 3.15 | Order confirmed and confirmation cue |
| 3.65 | The portal opens |
| 3.95 | The avatar and phone start falling into the portal |
| 4.50 | Cut to the in-game sky drop and type out the terms-and-conditions warning |
| 7.25 | Touchdown, music cue, and “Guess I'm selling smoothies.” |
| 9.10 | Handoff to Claim Plot |

## Artwork handoff

Use the storyboard sketches and keep the checkout lettering separate. The game renders prices, dialogue, and status states so they can change or type in on cue. The checkout uses one composition with independently animated parts and a placeholder illustration for each missing image.

The artist can deliver the layered source and a flattened preview for alignment, plus transparent PNG exports cropped to each layer's bounds for integration. Upload the pieces as Roblox image assets and put their IDs in `Checkout.Artwork` in `src/shared/Constants/PreTutorialIntro.luau`.

| Asset | Framing |
| --- | --- |
| `Backdrop` | Full 7:5 panel. Keep the avatar area clear on the left and the checkout area clear on the right. |
| `Avatar` | Transparent, cropped around the blocky character. The default pose is upright. The game moves and turns the entire layer into the portal. |
| `Phone` | Transparent phone shell, cropped around the outer edges. The game overlays a screen inset about 8% on each side and animates the tap separately. |
| `Portal` | Transparent, cropped around the full portal ellipse. The game expands it under the avatar. |

## Studio placement

- For each plot, add an Attachment named `PreTutorialDropOrigin` under `PlotIdentity` or one of its BaseParts. Place it in clear air above the corresponding `PlayerSpawnOrigin`. The animation uses the sky attachment's world position and the landing attachment's facing.
- For a shared entrance, put the same named Attachment under a BasePart in `Workspace.PreTutorialIntro`. A plot-specific attachment takes priority. With no valid attachment, the drop begins 180 studs above the landing position.
- Set the boolean Workspace attribute `DisablePreTutorialIntro` to true to bypass the sequence for Studio iteration.

Use Play and Start Server with two clients. Check the gap from confirmation to portal, the cut to the sky, the audio cues, and the tutorial handoff. Reset during the comic and the drop to check cleanup. Check the phone checkout and subtitle wrapping in portrait.
