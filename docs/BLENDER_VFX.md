# Blender presentation lifecycle

BlendVFX binds existing PlayerPlot instances. Gameplay ingestion, RPM/progress calculation, recipes, rewards, dispensing, reset semantics, and BlendProgressLights are unchanged.

## Ingredient notification correction

The previous observer compared a batch table received through BindableEvent with the original service table. Roblox copies table arguments, so the comparison rejected valid notifications before calling VFX. The mock boundary did not previously model that copying. See [Roblox's bindable argument documentation](https://create.roblox.com/docs/scripting/events/bindable).

BlendService now sends a private numeric notification token. Observers compare that scalar with the current batch's token, preserving stale-batch rejection without table identity. The API still returns a disconnectable RBXScriptConnection. Studio registration/notification logs count connected listeners. Batch reset does not reset the observers. Bootstrap injects the same BlendService instance into BlenderInput and BlendVFX; both initialize without yielding before Heartbeat ingestion.

TryInput notifies only after Consume succeeds and the batch is published. VFX logs receipt before owner filtering and verifies the current loaded batch. Rejections log their reason. CreateVisual is unchanged: it clones the ingredient template or uses its existing fallback. Copies are sanitized before entering IngredientVisuals: geometry/appearance only, no tags/attributes, anchored and noncollidable/nontouchable/nonqueryable. They tween from the accepted position to IngredientSlot1/2/3 WorldCFrames, with the legacy BlendVisualOrigin offsets retained when the slot set is incomplete (see BLENDER_VISUAL_TUNING.md) and survive LOADING/READY at zero progress. Start/reset/owner changes/detachment clear only the copies recorded as owned by that BlendVFX binding and cancel their tweens. Unrelated authored IngredientVisuals children are preserved. A fallback folder is removed only if it is empty. Reattachment restores loaded copies from the snapshot.

## Confirmed liquid presentation

The user confirmed the current SERVER Play hierarchy contains Blender.Liquid [Model] and its anchored Liquid [Part]. The earlier absent-hierarchy report came from an older Studio/runtime state; that investigation is resolved and no further hierarchy probe is needed.

Discovery selects that exact authored Blender.Liquid.Liquid Part first. Existing fallback paths and late-arrival handling remain defensive compatibility only. The anchored cylinder's authored size and pose define a full jar. Its local X axis must be vertical (either direction). The surface rises with normalized progress while the bottom stays fixed. Other orientations and unanchored parts show the liquid without changing geometry.

The liquid stays hidden at zero progress. From the first positive progress through completion and dispensing, transparency stays at 0.1 (90% opacity). Successful dispense drains the cylinder linearly over 1.2 seconds, even as gameplay resets to EMPTY. The hidden part returns to its authored color, size and pose. A new batch or ownership change cancels any unfinished drain.

Canonical color is the published BlendColor while developing and Result.Color on completion. Both come from BlendService's single existing ingredient BlendColor mean; the same Result.Color colors the dispensed cup.

## Blender particles

BlendParticlesEnabled is temporarily false in BlendVFX. Under BlendVisualOrigin, the component disables Sparkles and clears ParticleEmitters with names beginning with Puff or containing spark (case insensitive). The puff activity timer stays idle. Set the flag to true before starting a session to restore progress-driven puffs with a 0.35-second idle grace period and leave sparkle effects under authored control.

## Temporary Studio logs

All diagnostics are gated by IsStudio. Representative single-plot sequence:

```text
[BlendVFX] bound plot=Plot1
[BlendVFX] bound blender path=Workspace.Plots.Plot1.Blender
[BlendVFX] child name=Liquid class=Model
... one line per direct child ...
[BlendVFX] IngredientVisuals found=true
[BlendVFX] BlendVisualOrigin found=true
[BlendVFX] liquid container direct=true
[BlendVFX] liquid nested part=true
[BlendVFX] liquid descendant candidates=1
[BlendVFX] liquid found=true path=Workspace.Plots.Plot1.Blender.Liquid.Liquid
[BlendVFX] liquid anchored=true archivable=true
[BlendVFX] emitters found=4
[BlendService] ingredient observer connected observers=1
[BlendVFX] ObserveIngredientAccepted connected=true
[BlendVFX] reset
[BlendService] accepted notify ingredient=Ice observers=1
[BlendVFX] accepted ingredient=Ice
[BlendVFX] visual source found=true
[BlendVFX] visual created=BlendIngredientVisual
[BlendVFX] complete
... dispense/reset ...
[BlendVFX] reset
```

Actual child/property values and observer counts reflect the server's instances. Missing liquid prints false/zero/<none>. Arrival/removal logs liquid hierarchy changed and a discovery summary. State BLENDING at zero progress does not activate presentation. Progress updates do not log every frame. Dispensing/reset logs one reset transition.

## Validation

Run python tests/run_state_tests.py --luau <executable> --vfx-only. Tests use real BlendService/BlendVFX and physical BlenderInput code with simulated engine signals, copied batch-table event payloads, and controlled timers. They cover accepted copies, stale notifications, optional hierarchies, late liquid arrival, grace/pause/resume, completion/reset, and cleanup. They do not prove the cause of the user's Edit/Play hierarchy difference or verify graphics/replication.

In Studio, load three ingredients, spin partially, pause, resume, complete and dispense. Verify the bottom stays fixed, the color matches the cup, opacity stays constant, and no blender particles appear. Start a new batch during the drain to check cancellation.
