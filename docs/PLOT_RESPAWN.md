# Assigned plot respawns

The existing server bootstrap calls InitialSpawnService.ApplyCharacter for every
CharacterAdded event, including automatic respawns and manual resets. Unassigned players use the first available plot with a valid
PlotIdentity.PlayerSpawnOrigin attachment in SpawnOrder on each spawn. Other
players' 25-second arrival reservations are respected. This never claims a plot.
Only the first character can play the intro. Without an eligible marker the
character keeps native placement and proceeds directly to the tutorial.

On first arrival, a verified friend can join the host's team under the normal
join rules. If that team is unavailable, the closest free, unreserved marker
to the host takes priority over SpawnOrder. Resets use current membership or
the ordinary free plot order and never retry the invitation.

At startup and on insertion the server disables native spawning on the black
hole decoration matching Model (named Model) > SpawnLocation (named SpawnLocation)
with direct PointLight and Decal children. The light and decal remain intact.
Keep Enabled off in Studio if renaming the decoration. Use a distinct model name
for intentional spawn pads with both children.

After HumanoidRootPart is ready, TycoonService.GetPlot resolves the current active
session for both owners and teammates. There is no additional ownership registry.
The character pivots to PlotIdentity.PlayerSpawnOrigin.WorldCFrame multiplied by
CFrame.new(0, 3, 0). Teammates receive another four studs along the marker's local X
axis. Facing follows the attachment, and assembly velocities are cleared.

Membership is resolved after waiting; there are no further yields before the
teleport. Removed players, obsolete characters, dead characters and missing roots
are skipped. Missing or invalid markers retain default placement. Death timing, fall damage, session
ownership, character physics and ragdoll recovery are unchanged.

## Validation

Run the initial-spawn, plot-player-flow and fall-damage suites with
 tests/run_state_tests.py and the Luau CLI. Respawn-specific contracts live in
 tests/initial_spawn.spec.luau: repeated owner deaths, teammate resets, attachment
world position/facing, release and reassignment during root loading, stale/dead
characters, missing roots/markers and unclaimed fallback.

## Studio smoke checks

Each plot needs its existing PlotIdentity.PlayerSpawnOrigin Attachment with the
intended world position and facing. No new SpawnLocation, script or connection is
required. Verify that the marker and teammate offset have clear standing space.

With two clients:

1. Claim a plot and join it as a teammate. Kill each player through lethal fall
   damage, then use Reset Character. Both should return above that plot's marker,
   with the teammate offset and unchanged respawn delay.
2. Repeat each death/reset several times. Check the characters land normally,
   retain their avatar physics and never return to world origin instead of the
   assigned plot. Also reset while ragdolled and check the new rig recovers normally.
3. Leave or kick a teammate while dead, then claim a different plot before respawn.
   The next character should use the new plot. Release a session without assigning
   another plot and confirm the next available marker is used.
4. Reset an unclaimed player after their first arrival. Have a second client
   claim the original plot first. Confirm the reset uses the next free plot
   without replaying the intro or automatically claiming it.
5. Check that the black hole pad is disabled on the server and its visuals
   remain visible. With all plots taken, check that no intro starts there.

CLI doubles do not validate Roblox death/reset timing, physical landing, avatar
loading or multiplayer replication. These Studio playtests remain manual acceptance
checks and were not run as part of the automated validation.
