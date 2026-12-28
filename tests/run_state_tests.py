"""Run state, integration and presentation suites in independent Luau processes.

Usage: python tests/run_state_tests.py --luau /path/to/luau
Use --group to select a boundary, or --list to inspect the manifest.
These tests do not replace Studio physics/network playtests.
"""
import argparse
import ast
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def validate_suite_registrations(source):
    """Reject registrations Python would otherwise silently overwrite."""
    for node in ast.walk(ast.parse(source)):
        if not isinstance(node, ast.Assign) or not any(
            isinstance(target, ast.Name) and target.id == "SUITES" for target in node.targets
        ):
            continue
        seen = set()
        for key in node.value.keys:
            name = ast.literal_eval(key)
            if name in seen:
                raise ValueError(f"Duplicate suite registration: {name}")
            seen.add(name)


validate_suite_registrations(Path(__file__).read_text(encoding="utf-8"))
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--luau", default="luau")
selection = parser.add_mutually_exclusive_group()
selection.add_argument("--suite", action="append", help="Run named suites (repeatable)")
selection.add_argument("--fall-damage-fix-contracts", action="store_true", help="Run fall-damage correction contracts (now included in the normal fall-damage suite)")
selection.add_argument("--group", choices=("state", "integration", "presentation"))
selection.add_argument("--vfx-only", action="store_true", help="Run blender VFX presentation checks")
selection.add_argument("--world-only", action="store_true", help="Run ingredient world integration checks")
selection.add_argument("--throw-only", action="store_true", help="Run ingredient throw contracts")
selection.add_argument("--carry-only", action="store_true", help="Run carry state and presentation separately")
selection.add_argument("--sprint-only", action="store_true")
selection.add_argument("--customer-payout-only", action="store_true")
selection.add_argument("--customer-result-only", action="store_true")
selection.add_argument("--customer-queue-only", action="store_true")
selection.add_argument("--customer-only", action="store_true", help="Compatibility: run legacy customer/state prefix")
selection.add_argument("--customer-walk-only", action="store_true", help="Run customer walk and rig validation")
selection.add_argument("--customer-order-text-only", action="store_true", help="Run order text through spawning and yielding typewriter")
selection.add_argument("--customer-presentation-only", action="store_true", help="Run customer placement, names and walk presentation")
selection.add_argument("--request-validation-only", action="store_true", help="Run request state and serving integration")
selection.add_argument("--requests-only", action="store_true", help="Run request integration and placement separately")
selection.add_argument("--stash-only", action="store_true")
selection.add_argument("--smoothie-only", action="store_true", help="Run smoothie state, round-trip and geometry separately")
parser.add_argument("--list", action="store_true", help="List selected suites without executing")
args = parser.parse_args()
# Each entry gets a fresh Luau process. The legacy monolith is explicitly integration,
# because it still contains presentation and Studio-adapter checks (see README.md).
SUITES = {
    "cash-boost": ("state", ("cash_boost.spec.luau",)),
    "protection": ("state", ("protection.spec.luau",)),
    "protection-gameplay": ("integration", ("fixtures/smoothie.luau", "fixtures/bat_combat.luau", "protection_gameplay.spec.luau")),
    "protection-ice": ("integration", ("fixtures/icegun.luau", "protection_ice.spec.luau")),
    "tasks": ("state", ("tasks.spec.luau",)),
    "tasks-serve": ("integration", ("fixtures/customer_payout.luau", "tasks_serve.spec.luau")),
    "tasks-steal": ("integration", ("fixtures/smoothie.luau", "tasks_steal.spec.luau")),
    "tasks-ui": ("presentation", ("tasks_ui.spec.luau",)),
    "lucky-hud": ("presentation", ("lucky_hud.spec.luau",)),
    "lucky-handoff": ("presentation", ("lucky_handoff.spec.luau",)),
    "lucky-sprint": ("state", ("lucky_sprint.spec.luau",)),
    "lucky-inventory": ("integration", ("fixtures/smoothie.luau", "lucky_inventory.spec.luau")),
    "lucky-combat": ("integration", ("fixtures/smoothie.luau", "fixtures/bat_combat.luau", "lucky_combat.spec.luau")),
    "lucky-block": ("state", ("fixtures/lucky_visual_geometry.luau", "lucky_block.spec.luau")),
    "lucky-block-roulette": ("presentation", ("lucky_block_roulette.spec.luau",)),
    "lucky-block-view": ("presentation", ("lucky_block_view.spec.luau",)),
    "lucky-block-controller": ("presentation", ("lucky_block_controller.spec.luau",)),
    "starter-stash": ("integration", ("fixtures/smoothie.luau", "fixtures/stash_persistence.luau", "starter_stash.spec.luau")),
    "tutorial": ("state", ("tutorial.spec.luau",)),
    "tutorial-beam-stability": ("presentation", ("tutorial_beam_stability.spec.luau",)),
    "initial-spawn": ("integration", ("initial_spawn.spec.luau",)),
    "tutorial-hints": ("presentation", ("tutorial_hints.spec.luau",)),
    "tutorial-targets": ("presentation", ("tutorial_targets.spec.luau",)),
    "tutorial-claim": ("integration", ("fixtures/smoothie.luau", "fixtures/stash_persistence.luau", "tutorial_claim.spec.luau")),
    "tutorial-gameplay": ("integration", ("fixtures/smoothie.luau", "fixtures/stash_persistence.luau", "fixtures/intro_customers.luau", "tutorial_gameplay.spec.luau")),
    "admin": ("integration", ("admin.spec.luau",)),
    "admin-legacy": ("integration", ("admin_legacy.spec.luau", "admin.spec.luau")),
    "bad-customer-presentation": ("presentation", ("bad_customer_presentation.spec.luau",)),
    "bad-customers": ("integration", ("fixtures/customer_queue.luau", "bad_customers.spec.luau")),
    "bad-customer-stash": ("integration", ("fixtures/smoothie.luau", "bad_customer_stash.spec.luau")),
    "muncher-rewards": ("state", ("muncher_rewards.spec.luau",)),
    "muncher-vacuum": ("integration", ("fixtures/smoothie.luau", "muncher_vacuum.spec.luau")),
    "blender-vacuum": ("integration", ("blender_vacuum.spec.luau",)),
    "muncher": ("integration", ("fixtures/smoothie.luau", "muncher.spec.luau")),
    "muncher-presentation": ("presentation", ("muncher_presentation.spec.luau",)),
    "muncher-artwork-coverage": ("presentation", ("muncher_artwork_coverage.spec.luau",)),
    "ingredient-cleanup": ("integration", ("fixtures/smoothie.luau", "ingredient_cleanup.spec.luau")),
    "jacked-noob": ("state", ("jacked_noob.spec.luau",)),
    "jacked-noob-inventory": ("integration", ("fixtures/smoothie.luau", "jacked_noob_inventory.spec.luau")),
    "ripeness": ("state", ("ripeness.spec.luau",)),
    "ripeness-presentation": ("presentation", ("ripeness_presentation.spec.luau",)),
    "ripeness-lifecycle": ("integration", ("fixtures/smoothie.luau", "ripeness_lifecycle.spec.luau")),
    "announcements": ("integration", ("fixtures/smoothie.luau", "announcements.spec.luau")),
    "announcement-presentation": ("presentation", ("announcement_presentation.spec.luau",)),
    "discovery": ("state", ("discovery.spec.luau",)),
    "discovery-inventory": ("integration", ("fixtures/smoothie.luau", "discovery_inventory.spec.luau")),
    "discovery-customers": ("integration", ("fixtures/customer_requests.luau", "discovery_customers.spec.luau")),
    "gameplay-sfx": ("integration", ("fixtures/smoothie.luau", "gameplay_sfx.spec.luau")),
    "stash-expansion": ("integration", ("fixtures/smoothie.luau", "stash_expansion.spec.luau")),
    "farm-boost": ("integration", ("fixtures/smoothie.luau", "fixtures/farm.luau", "farm_boost.spec.luau")),
    "farm": ("integration", ("fixtures/smoothie.luau", "fixtures/farm.luau", "farm.spec.luau")),
    "upgrade-sync": ("integration", ("fixtures/smoothie.luau", "upgrade_sync.spec.luau")),
    "npc-combat": ("integration", ("npc_combat.spec.luau",)),
    "jacked-noob-hit-presentation": ("presentation", ("jacked_noob_hit_presentation.spec.luau",)),
    "bat-knockback": ("state", ("fixtures/smoothie.luau", "bat_knockback.spec.luau")),
    "combat-launch": ("integration", ("fixtures/smoothie.luau", "fixtures/bat_combat.luau", "combat_launch.spec.luau")),
    "combat": ("integration", ("fixtures/smoothie.luau", "fixtures/bat_combat.luau", "combat.spec.luau")),
    "plot-player-flow": ("integration", ("fixtures/smoothie.luau", "plot_player_flow.spec.luau")),
    "plot-session-races": ("integration", ("fixtures/smoothie.luau", "plot_session_races.spec.luau")),
    "plot-session-progression": ("integration", ("fixtures/smoothie.luau", "plot_session_progression.spec.luau")),
    "plot-session-requests": ("integration", ("fixtures/smoothie.luau", "plot_session_requests.spec.luau")),
    "plot-session": ("integration", ("fixtures/smoothie.luau", "plot_session.spec.luau")),
    "throw": ("state", ("fixtures/carry.luau", "ingredient_throw.spec.luau")),
    "throw-multiplayer": ("integration", ("fixtures/smoothie.luau", "throw_multiplayer.spec.luau")),
    "throw-blender": ("integration", ("fixtures/carry.luau", "ingredient_throw_blender.spec.luau")),
    "carry-selection": ("integration", ("fixtures/smoothie.luau", "carry_selection.spec.luau")),
    "carry-input": ("integration", ("fixtures/carry.luau", "carry_input.spec.luau")),
    "ingredient-slots": ("integration", ("fixtures/smoothie.luau", "ingredient_slots.spec.luau")),
    "carry": ("state", ("fixtures/carry.luau", "ingredient_carry.spec.luau")),
    "stash": ("state", ("stash_interaction.spec.luau",)),
    "stash-integration": ("integration", ("fixtures/smoothie.luau", "stash_integration.spec.luau")),
    "smoothie-world": ("state", ("fixtures/smoothie.luau", "smoothie_world.spec.luau")),
    "smoothie": ("state", ("fixtures/smoothie.luau", "smoothie_items.spec.luau")),
    "smoothie-dispense": ("state", ("fixtures/smoothie.luau", "smoothie_dispense.spec.luau")),
    "economy-config": ("state", ("economy_config.spec.luau",)),
    "economy-origin": ("integration", ("fixtures/smoothie.luau", "economy_origin_lifecycle.spec.luau")),
    "ingredient-respawn-timer-origin": ("presentation", ("ingredient_respawn_timer_origin.spec.luau",)),
    "economy-supply": ("integration", ("fixtures/smoothie.luau", "economy_supply.spec.luau")),
    "customer-payout": ("state", ("customer_payout.spec.luau",)),
    "tutorial-payout-serve": ("integration", ("fixtures/customer_payout.luau", "fixtures/intro_customers.luau", "tutorial_payout_serve.spec.luau")),
    "customer-payout-serve": ("integration", ("fixtures/customer_payout.luau", "customer_payout_serve.spec.luau")),
    "customer-result": ("presentation", ("customer_result.spec.luau",)),
    "customer-queue": ("integration", ("fixtures/customer_queue.luau", "customer_queue.spec.luau")),
    "customer-serve-anywhere": ("integration", ("fixtures/customer_queue.luau", "customer_serve_anywhere.spec.luau")),
    "customer-bat": ("integration", ("fixtures/customer_queue.luau", "customer_bat.spec.luau")),
    "customer-validation": ("state", ("customer_validation.spec.luau",)),
    "customer-compatibility": ("state", ("customer_compatibility.spec.luau",)),
    "sprint": ("state", ("sprint.spec.luau",)),
    "wings-input": ("presentation", ("fixtures/wings.luau", "wings_input.spec.luau")),
    "wings-pose": ("presentation", ("fixtures/wings.luau", "wings_pose.spec.luau")),
    "wings-flight": ("integration", ("fixtures/wings.luau", "wings_flight.spec.luau")),
    "wings-ownership": ("state", ("fixtures/wings.luau", "wings_ownership.spec.luau")),
    "fall-damage": ("state", ("fall_damage.spec.luau",)),
    "health-regen": ("state", ("health_regen.spec.luau",)),
    "legacy-state": ("integration", ("server_state.spec.luau",)),
    "legacy-movement": ("integration", ("legacy_movement.spec.luau",)),
    "request-selection": ("integration", ("fixtures/customer_requests.luau", "customer_request_selection.spec.luau")),
    "customer-order-simulation": ("integration", ("customer_order_simulation.spec.luau",)),
    "customer-wildcard": ("integration", ("fixtures/customer_requests.luau", "customer_wildcard.spec.luau")),
    "requests": ("integration", ("fixtures/customer_requests.luau", "customer_requests.spec.luau")),
    "world": ("integration", ("ingredient_world.spec.luau",)),
    "smoothie-roundtrip": ("integration", ("fixtures/smoothie.luau", "smoothie_roundtrip.spec.luau")),
    "smoothie-survivors": ("integration", ("fixtures/smoothie.luau", "smoothie_survivors.spec.luau")),
    "bat-controller": ("presentation", ("bat_controller.spec.luau",)),
    "ingredient-hold": ("presentation", ("ingredient_hold.spec.luau",)),
    "unstuck-ui": ("presentation", ("fixtures/smoothie.luau", "fixtures/ragdoll_physics.luau", "fixtures/unstuck_geometry.luau", "unstuck_ui.spec.luau")),
    "unstuck": ("state", ("fixtures/smoothie.luau", "fixtures/ragdoll_physics.luau", "fixtures/unstuck_geometry.luau", "fixtures/unstuck_service.luau", "unstuck.spec.luau")),
    "unstuck-fallback": ("integration", ("fixtures/smoothie.luau", "fixtures/ragdoll_physics.luau", "fixtures/unstuck_geometry.luau", "fixtures/unstuck_service.luau", "unstuck_fallback.spec.luau")),
    "unstuck-placement": ("integration", ("fixtures/smoothie.luau", "fixtures/ragdoll_physics.luau", "fixtures/unstuck_geometry.luau", "unstuck_placement.spec.luau")),
    "ragdoll": ("presentation", ("fixtures/smoothie.luau", "fixtures/ragdoll_physics.luau", "ragdoll.spec.luau")),
    "vfx": ("presentation", ("vfx_runner.spec.luau",)),
    "carry-presentation": ("presentation", ("fixtures/carry.luau", "carry_presentation.spec.luau")),
    "smoothie-geometry": ("presentation", ("fixtures/smoothie.luau", "smoothie_geometry.spec.luau")),
    "customer-order-text": ("presentation", ("customer_order_text.spec.luau",)),
    "customer-orders": ("presentation", ("customer_order_queue.spec.luau",)),
    "customer-placement": ("presentation", ("customer_placement.spec.luau",)),
    "customer-routing": ("presentation", ("customer_routing.spec.luau",)),
    "customer-walk": ("presentation", ("customer_walk.spec.luau",)),
    "client-presentation": ("presentation", ("client_presentation.spec.luau",)),
    "plot-identity": ("presentation", ("fixtures/smoothie.luau", "plot_identity.spec.luau")),
    "plot-session-feedback": ("presentation", ("fixtures/smoothie.luau", "plot_session_feedback.spec.luau")),
    "blend-presentation": ("presentation", ("fixtures/smoothie.luau", "blend_presentation.spec.luau")),
    "stash-presentation": ("presentation", ("stash_presentation.spec.luau",)),
    "stash-capacity-indicators": ("presentation", ("stash_capacity_indicators.spec.luau",)),
    "stash-prompts": ("presentation", ("stash_prompt.spec.luau",)),
    "gameplay-audio": ("presentation", ("gameplay_audio.spec.luau",)),
    "player-head-stash": ("presentation", ("player_head_stash.spec.luau",)),
    "player-head-blender-visual": ("presentation", ("player_head_blender_visual.spec.luau",)),
    "player-head-visual": ("integration", ("player_head_visual.spec.luau",)),
    "player-head": ("integration", ("fixtures/smoothie.luau", "player_head.spec.luau")),
    "stand-invite": ("presentation", ("stand_invite.spec.luau",)),
    "stand-editor": ("presentation", ("fixtures/stand_graphemes.luau", "stand_editor.spec.luau")),
    "stand-identity": ("integration", ("fixtures/smoothie.luau", "fixtures/stand_graphemes.luau", "stand_identity.spec.luau")),
    "stand-sign": ("presentation", ("stand_sign.spec.luau",)),
    "icegun-display": ("integration", ("fixtures/icegun.luau", "icegun_display.spec.luau")),
    "icegun-initial-owner": ("integration", ("fixtures/icegun.luau", "fixtures/icegun_input.luau", "icegun_initial_owner.spec.luau")),
    "icegun-input": ("presentation", ("fixtures/icegun.luau", "fixtures/icegun_input.luau", "icegun_input.spec.luau")),
    "icegun-presentation": ("presentation", ("fixtures/icegun.luau", "icegun_presentation.spec.luau")),
    "ice-ray-audio": ("presentation", ("fixtures/icegun.luau", "fixtures/combat_presentation.luau", "ice_ray_audio.spec.luau")),
    "ice-shotgun-vfx": ("presentation", ("fixtures/icegun.luau", "fixtures/combat_presentation.luau", "ice_shotgun_vfx.spec.luau")),
    "character-status-outlines": ("presentation", ("fixtures/icegun.luau", "fixtures/combat_presentation.luau", "character_status_outlines.spec.luau")),
    "ice-shotgun-results": ("integration", ("fixtures/icegun.luau", "ice_shotgun_results.spec.luau")),
    "icegun-entitlement": ("state", ("fixtures/icegun.luau", "icegun_entitlement.spec.luau")),
    "freeze-status": ("state", ("fixtures/icegun.luau", "freeze_status.spec.luau")),
    "freeze-bat": ("integration", ("fixtures/smoothie.luau", "fixtures/bat_combat.luau", "freeze_bat.spec.luau")),
    "icegun-simulated-combat": ("integration", ("fixtures/icegun.luau", "icegun_simulated_combat.spec.luau", "icegun_combat.spec.luau")),
    "icegun-aim": ("integration", ("fixtures/icegun.luau", "icegun_aim.spec.luau")),
    "icegun-combat": ("integration", ("fixtures/icegun.luau", "icegun_combat.spec.luau")),
    "ice-ray-radial": ("integration", ("fixtures/icegun.luau", "ice_ray_radial.spec.luau")),
}
# Read the whole manifest, including unselected suites and the common prefix.
for file in ("fixtures/roblox.luau", "fixtures/session.luau", *(file for _, files in SUITES.values() for file in files)):
    (ROOT / "tests" / file).read_text(encoding="utf-8")

focused = {
    "fall_damage_fix_contracts": ("fall-damage",),
    "vfx_only": ("vfx",),
    "world_only": ("world",),
    "throw_only": ("throw", "throw-blender"),
    "carry_only": ("carry", "throw", "ingredient-slots", "carry-selection", "carry-input", "carry-presentation"),
    "sprint_only": ("sprint",),
    "customer_payout_only": ("customer-payout", "customer-payout-serve", "tutorial-payout-serve"),
    "customer_result_only": ("customer-result",),
    "customer_queue_only": ("customer-queue",),
    "customer_only": ("legacy-state",),
    "request_validation_only": ("customer-validation", "customer-compatibility", "request-selection", "requests", "customer-wildcard"),
    "requests_only": ("request-selection", "requests", "customer-placement", "customer-walk"),
    "customer_order_text_only": ("customer-order-text",),
    "customer_presentation_only": ("customer-order-text", "customer-orders", "customer-placement", "customer-walk"),
    "customer_walk_only": ("customer-walk", "customer-routing"),
    "stash_only": ("stash", "stash-integration", "stash-presentation", "stash-capacity-indicators", "stash-prompts"),
    "smoothie_only": ("smoothie-world", "smoothie", "smoothie-dispense", "smoothie-roundtrip", "smoothie-survivors", "smoothie-geometry"),
}
selected = args.suite or next((names for flag, names in focused.items() if getattr(args, flag)), None)
if selected is None:
    selected = tuple(name for name, (group, _) in SUITES.items() if not args.group or group == args.group)
if args.list:
    for name in selected:
        print(f"{SUITES[name][0]}: {name}")
    raise SystemExit(0)
sources = {}
sources["TasksController"] = (ROOT / "src/client/Controllers/TasksController.luau").read_text(encoding="utf-8")
for name in ("TasksGui", "UIRegistry", "CashRewardState"):
    sources[name] = (ROOT / f"src/client/UI/{name}.luau").read_text(encoding="utf-8")
for directory in ("src/shared/Constants", "src/server/Services", "src/server/Admin"):
    for path in (ROOT / directory).glob("*.luau"):
        sources[path.stem] = path.read_text(encoding="utf-8")
sources["TutorialTargets"] = (ROOT / "src/shared/TutorialTargets.luau").read_text(encoding="utf-8")
sources["ClaimProfile"] = (ROOT / "src/shared/ClaimProfile.luau").read_text(encoding="utf-8")
for name in ("AnnouncementBanner", "TutorialHintText", "TutorialBeamFlow"):
    sources[name] = (ROOT / f"src/client/UI/{name}.luau").read_text(encoding="utf-8")
sources["RareIngredientPresentationController"] = (ROOT / "src/client/Controllers/RareIngredientPresentationController.luau").read_text(encoding="utf-8")
sources["TutorialPresentationState"] = (ROOT / "src/client/Controllers/TutorialPresentationState.luau").read_text(encoding="utf-8")
sources["TutorialHintController"] = (ROOT / "src/client/Controllers/TutorialHintController.luau").read_text(encoding="utf-8")
sources["TutorialObjectiveMarker"] = (ROOT / "src/client/UI/TutorialObjectiveMarker.luau").read_text(encoding="utf-8")
sources["TutorialGleamController"] = (ROOT / "src/client/Controllers/TutorialGleamController.luau").read_text(encoding="utf-8")
for name in ("WingsHoldSensor", "WingsController", "WingsShopAdapter", "IceGunShopAdapter", "IceGunController", "IceGunDisplayController"):
    sources[name] = (ROOT / f"src/client/Controllers/{name}.luau").read_text(encoding="utf-8")
for name in ("IceShotgunPresentationController", "CharacterStatusOutlineController"):
    sources[name] = (ROOT / f"src/client/Controllers/{name}.luau").read_text(encoding="utf-8")
sources["IceShotgunFireView"] = (ROOT / "src/client/UI/IceShotgunFireView.luau").read_text(encoding="utf-8")
sources["IceGunDisplayComponent"] = (ROOT / "src/server/Components/IceGunDisplay.luau").read_text(encoding="utf-8")
sources["BatController"] = (ROOT / "src/client/Controllers/BatController.luau").read_text(encoding="utf-8")
sources["UpgradeDisplay"] = (ROOT / "src/client/UI/UpgradeDisplay.luau").read_text(encoding="utf-8")
sources["StashPresentation"] = (ROOT / "src/server/Components/StashPresentation.luau").read_text(encoding="utf-8")
sources["IngredientPickupPromptStyle"] = (ROOT / "src/client/UI/IngredientPickupPromptStyle.luau").read_text(encoding="utf-8")
sources["MuncherPreviewCache"] = (ROOT / "src/client/UI/MuncherPreviewCache.luau").read_text(encoding="utf-8")
sources["MuncherImagePreloader"] = (ROOT / "src/client/UI/MuncherImagePreloader.luau").read_text(encoding="utf-8")
sources["MuncherEffects"] = (ROOT / "src/client/UI/MuncherEffects.luau").read_text(encoding="utf-8")
sources["MuncherPresentation"] = (ROOT / "src/server/Components/MuncherPresentation.luau").read_text(encoding="utf-8")
sources["MuncherReveal"] = (ROOT / "src/server/Components/MuncherReveal.luau").read_text(encoding="utf-8")
sources["TutorialTooltip"] = (ROOT / "src/client/UI/TutorialTooltip.luau").read_text(encoding="utf-8")
sources["MuncherPresentationController"] = (ROOT / "src/client/Controllers/MuncherPresentationController.luau").read_text(encoding="utf-8")
sources["MuncherComponent"] = (ROOT / "src/server/Components/Muncher.luau").read_text(encoding="utf-8")
sources["AnnouncementFormat"] = (ROOT / "src/shared/AnnouncementFormat.luau").read_text(encoding="utf-8")
sources["IngredientName"] = (ROOT / "src/shared/IngredientName.luau").read_text(encoding="utf-8")
sources["SmoothieSummary"] = (ROOT / "src/shared/SmoothieSummary.luau").read_text(encoding="utf-8")
sources["IngredientItem"] = (ROOT / "src/shared/IngredientItem.luau").read_text(encoding="utf-8")
sources["RipenessDisplayState"] = (ROOT / "src/client/UI/RipenessDisplayState.luau").read_text(encoding="utf-8")
sources["RadialProgress"] = (ROOT / "src/client/UI/RadialProgress.luau").read_text(encoding="utf-8")
sources["RipenessPresentationController"] = (ROOT / "src/client/Controllers/RipenessPresentationController.luau").read_text(encoding="utf-8")
sources["RipenessTutorialText"] = (ROOT / "src/client/UI/RipenessTutorialText.luau").read_text(encoding="utf-8")
sources["MoneyFormat"] = (ROOT / "src/shared/MoneyFormat.luau").read_text(encoding="utf-8")
sources["StashPromptController"] = (ROOT / "src/client/Controllers/StashPromptController.luau").read_text(encoding="utf-8")
sources["StashComponent"] = (ROOT / "src/server/Components/Stash.luau").read_text(encoding="utf-8")
sources["BlendVFX"] = (ROOT / "src/server/Components/BlendVFX.luau").read_text(encoding="utf-8")
sources["BlendVFXTests"] = (ROOT / "tests/blend_vfx.spec.luau").read_text(encoding="utf-8")
sources["InteractionPromptPresentation"] = (ROOT / "src/client/UI/InteractionPromptPresentation.luau").read_text(encoding="utf-8")
sources["MobilePromptDebug"] = (ROOT / "src/shared/MobilePromptDebug.luau").read_text(encoding="utf-8")
sources["MobilePromptTouchTargets"] = (ROOT / "src/client/UI/MobilePromptTouchTargets.luau").read_text(encoding="utf-8")
sources["IngredientSpawnDisplayController"] = (ROOT / "src/client/Controllers/IngredientSpawnDisplayController.luau").read_text(encoding="utf-8")
sources["IngredientRespawnTimerOrigin"] = (ROOT / "src/shared/IngredientRespawnTimerOrigin.luau").read_text(encoding="utf-8")
sources["WorldBillboardStyle"] = (ROOT / "src/shared/WorldBillboardStyle.luau").read_text(encoding="utf-8")
sources["Types"] = (ROOT / "src/shared/Types.luau").read_text(encoding="utf-8")
sources["BlenderVacuumComponent"] = (ROOT / "src/server/Components/BlenderVacuum.luau").read_text(encoding="utf-8")
sources["BlenderInputComponent"] = (ROOT / "src/server/Components/BlenderInput.luau").read_text(encoding="utf-8")
sources["IngredientSpawnComponent"] = (ROOT / "src/server/Components/IngredientSpawn.luau").read_text(encoding="utf-8")
sources["AnnouncedIngredientSpawn"] = (ROOT / "src/server/Components/AnnouncedIngredientSpawn.luau").read_text(encoding="utf-8")
sources["IngredientPickupComponent"] = (ROOT / "src/server/Components/IngredientPickup.luau").read_text(encoding="utf-8")
sources["DispenserComponent"] = (ROOT / "src/server/Components/Dispenser.luau").read_text(encoding="utf-8")
sources["GameplayPresentationController"] = (ROOT / "src/client/Controllers/GameplayPresentationController.luau").read_text(encoding="utf-8")
sources["GameplayAudioController"] = (ROOT / "src/client/Controllers/GameplayAudioController.luau").read_text(encoding="utf-8")
sources["ServerBootstrap"] = (ROOT / "src/server/init.server.luau").read_text(encoding="utf-8")
sources["ClientBootstrap"] = (ROOT / "src/client/init.client.luau").read_text(encoding="utf-8")
sources["CustomerOrderController"] = (ROOT / "src/client/Controllers/CustomerOrderController.luau").read_text(encoding="utf-8")
sources["CarryInputController"] = (ROOT / "src/client/Controllers/CarryInputController.luau").read_text(encoding="utf-8")
sources["IngredientHoldController"] = (ROOT / "src/client/Controllers/IngredientHoldController.luau").read_text(encoding="utf-8")
sources["SessionInteractionController"] = (ROOT / "src/client/Controllers/SessionInteractionController.luau").read_text(encoding="utf-8")
sources["StandInviteController"] = (ROOT / "src/client/Controllers/StandInviteController.luau").read_text(encoding="utf-8")
sources["StandIdentityController"] = (ROOT / "src/client/Controllers/StandIdentityController.luau").read_text(encoding="utf-8")
sources["StandNameEditor"] = (ROOT / "src/client/UI/StandNameEditor.luau").read_text(encoding="utf-8")
sources["PanelManager"] = (ROOT / "src/client/UI/PanelManager.luau").read_text(encoding="utf-8")
sources["PlotIdentityController"] = (ROOT / "src/client/Controllers/PlotIdentityController.luau").read_text(encoding="utf-8")
sources["UnstuckController"] = (ROOT / "src/client/Controllers/UnstuckController.luau").read_text(encoding="utf-8")
sources["SprintController"] = (ROOT / "src/client/Controllers/SprintController.luau").read_text(encoding="utf-8")
for name in ("LuckyBlockSequence", "LuckyBlockView", "LuckyBlockVisual", "LuckyBlockPickupHandoff", "LuckyBlockMessages", "LuckyBlockHud"):
    sources[name] = (ROOT / f"src/client/UI/{name}.luau").read_text(encoding="utf-8")
sources["LuckyBlockRewardVisual"] = (ROOT / "src/shared/LuckyBlockRewardVisual.luau").read_text(encoding="utf-8")
for name in ("LuckyBlockHudController", "LuckyBlockPresentationController"):
    sources[name] = (ROOT / f"src/client/Controllers/{name}.luau").read_text(encoding="utf-8")
sources["LuckyBlockRouletteController"] = (ROOT / "src/client/Controllers/LuckyBlockRouletteController.luau").read_text(encoding="utf-8")
sources["IngredientPreviewGeometry"] = (ROOT / "src/shared/IngredientPreviewGeometry.luau").read_text(encoding="utf-8")
source_bundle = (
    "local customerOnly = " + str(args.customer_only).lower() + "\nlocal sources = {\n"
    + "\n".join(f"[{json.dumps(name)}] = {json.dumps(source, ensure_ascii=False)}," for name, source in sources.items())
    + "\n}\n"
)
fixture = (ROOT / "tests/fixtures/roblox.luau").read_text(encoding="utf-8")
fixture += "\n" + (ROOT / "tests/fixtures/session.luau").read_text(encoding="utf-8")
results = []
with tempfile.TemporaryDirectory(prefix="blender-state-tests-") as directory:
    for name in selected:
        group, files = SUITES[name]
        print(f"\n[{group}] {name}", flush=True)
        # Specs keep their locals together, while a legacy early return cannot skip reporting.
        output = Path(directory) / f"{name}.luau"
        spec = "\n".join(
            (ROOT / "tests" / file).read_text(encoding="utf-8") for file in files
        )
        report = '\nprint(string.format("COUNTS: %d behavioral assertions; %d setup validations", count, setupCount))\n'
        output.write_text(
            source_bundle + fixture + "\nlocal function runSuite()\n" + spec + "\nend\nrunSuite()" + report,
            encoding="utf-8",
        )
        try:
            result = subprocess.run([args.luau, str(output)], cwd=ROOT, check=False)
            passed = result.returncode == 0
        except OSError as error:
            print(f"Cannot execute {args.luau}: {error}", flush=True)
            passed = False
        results.append((group, name, passed))
print("\nRESULTS", flush=True)
for group in ("state", "integration", "presentation"):
    entries = [(name, passed) for category, name, passed in results if category == group]
    if entries:
        print(f"[{group}] {sum(passed for _, passed in entries)}/{len(entries)} suites passed")
        for name, passed in entries:
            print(f"  {'PASS' if passed else 'FAIL'} {name}")
raise SystemExit(0 if all(passed for _, _, passed in results) else 1)
