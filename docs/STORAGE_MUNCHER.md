# Helpers • Storage Muncher

Keep the Figma layer `LeftMenu > Pet_button_smooth` as shown. Leave the open action blank. The controller recognizes both `Pet_button_smooth` and the exported `Pet` as direct GuiButton children of LeftMenu. It hides the fallback paw while an imported button is bound. The existing HelpersButton, PetsButton and BlenderUI toggle bindings still work.

## Storage

- Each player has three carry slots. The old personal carry upgrade is retired. Lucky ingredient prizes require enough free slots for the whole award and stay available until claimed or expired.
- Select an ingredient and press **Pass** beside the Helpers button or in the menu. If no ingredient is equipped, the label identifies the newest available ingredient. Smoothies cannot be passed.
- **Take** returns the last ingredient passed. The helper has a separate stack of 3–6 ingredients. Only the player has tools and hotbar slots. Empty the helper before choosing **Unequip**.
- Cargo survives a character reset and clears when the player leaves. Tiers 2 and 3 boost movement while the helper is full. Tier 4 gives the boost at any load while equipped.

## Setup and verification

Prices and the optional dedicated tier-one pass ID are in `src/shared/Constants/Pets.luau`. Zero hides the Robux option. The server verifies pass ownership. Cash uses the plot wallet and upgrades belong to the buyer. Live servers save the highest purchased tier in StorageMuncher_v1. Studio uses memory. A failed load blocks purchases. Cash charges and saves are separate and a prolonged outage may lose progress.

1. Time first adoption after the market tutorial and three serves against the 2–3 minute target. Without adoption, check farm guidance after five serves and $20,000.
2. Test touch drag, mouse drag and gamepad arrows in the preview. The placeholder is a plain sphere. Check the heading dot, menu transitions and mobile shortcut positions.
3. With two players, fill three slots and try a fourth pickup. Pass the middle item and check that both clients see its visual over the sphere. Try Take with full hands, then free a slot and retry. Check reset, unequip, sprint and movement locks.
4. In a published test experience verify canceled and completed prompts, returning pass ownership and tier restoration.

Run `python tests/run_state_tests.py --suite pets --suite carry --suite carry-selection --suite lucky-inventory --suite tutorial --suite stash`, `python tests/run_hotbar_tests.py` and `python tests/run_upgrade_ui_tests.py` with Luau on PATH.
