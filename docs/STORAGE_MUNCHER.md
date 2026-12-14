# Pets • Storage Muncher

The blue paw opens a Luau panel managed alongside Upgrades and Index. To use Framewisp art, add a GuiButton beneath Index in LeftMenu named `PetsButton` or give it the string attribute `BlenderUI` = `Toggle:Pets`. Leave its Figma action empty. The client handles activation and hides the fallback paw.

Tune prices and set the optional tier-one game pass ID in `src/shared/Constants/Pets.luau`. Zero hides Robux. Use a dedicated pass for this experience. The client loads the on-sale price and the server verifies ownership. Cash purchases use the current plot wallet. Only the buyer receives the pet. Upgrades equip it. Resting lasts until re-equipped or rejoining.

Live servers save the highest purchased tier per user in StorageMuncher_v1. Studio runs in memory. Pass-only ownership is checked on join. Cash charges and tier saves are separate operations. On a failed load the server blocks purchases. If all five save attempts fail, the menu warns that progress may be lost.

## Playtest

1. Start two clients. Complete the market tutorial and serve three customers. Time the first affordable adoption against the 2–3 minute target. Without adoption, check the farm hint returns at five serves with $20,000. Buying the pet allows the farm hint sooner.
2. Check phone landscape, desktop and gamepad. Open Pets, then another major menu. Reset and verify only one paw and one helper per owner. Inspect the tray from both clients while turning and jumping.
3. Adopt with shared cash. Fill three base slots, then three extra. Throw from the middle, store and retrieve, mix in a smoothie and die. Check inventory counts and tray reflow. Existing carry upgrades still increase the base separately.
4. Check the full-load speed boost at tiers 2 and 3 and constant bonus at tier 4. Test sprint, rest, re-equip and movement locks.
5. In a published test experience check a canceled and completed pass prompt, a returning owner and a cash upgrade after the pass. Rejoin after cash purchases to confirm persistence.

Run `python tests/run_state_tests.py --suite pets --suite carry --suite tutorial --suite lucky-inventory` with Luau on PATH.
