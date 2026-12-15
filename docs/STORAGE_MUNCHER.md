# Helpers • Storage Muncher

## Gameplay

Players keep three slots. When those slots fill, eligible ingredients go to the equipped helper, including stash withdrawals and ingredient rewards. Only player-held items become tools. Smoothies always need a player slot. Lucky packs need space for the entire pack across both inventories.

Throwing or storing an item frees a slot. The oldest helper ingredient moves into it automatically. Serving a smoothie and consuming a carried ingredient also refill available space. A failed refill leaves the item with the helper. A successful bat stun scatters both stacks together and skips refilling. The existing smoothie protection applies. Empty the helper before unequipping.

Tier 1 holds three ingredients. Tiers 2 and 3 hold four and five with 5% and 10% speed while full. Tier 4 holds six with 10% speed at any load. Cargo lasts for the session and survives character resets. The old personal capacity upgrade is retired.

## Framewisp handoff

Keep `LeftMenu > Pet_button_smooth`. Optional `Badge` inside the paw appears after market guidance and three serves. Leave open and close actions blank so the controller handles visibility. Until the standalone panel exists, the paw opens Upgrades and its existing CarryCapacityCard buys or upgrades the helper.

Create a frame named `Helpers` directly under the desktop, next to Upgrades. Its initial visibility is hidden at binding. Both raw button names and stripped exports work. Use unique names anywhere inside the panel. Use editable text layers for dynamic labels.

| Figma layer | Behavior |
| --- | --- |
| Buy_button_smooth | Buy or upgrade using shared cash |
| BuyLabel, PurchasePrice | Action and current price |
| Close_button_smooth | Close panel |
| Equip_button_smooth, EquipLabel | Optional equip or unequip |
| Robux_button_smooth, RobuxPrice | Optional tier-one pass |
| UpgradeTitle, Tier, StorageCount | Name, tier and occupied slots |
| Description, NextPerk | Current and next perks |
| CurrentValue, NextValue | Current and next capacities |
| Status | Optional purchase and save feedback |
| HelperPreview | Optional empty frame for a draggable 3D viewport |

A dedicated panel hides the legacy card. No extra generated interface appears. The existing sphere remains a placeholder. Set the optional pass ID in `src/shared/Constants/Pets.luau`. Zero hides the Robux option. The server verifies ownership. The buyer owns the tier. Live servers save the highest tier in StorageMuncher_v1. Studio uses memory. A failed load blocks purchases. Cash charges and saves are separate and a prolonged outage can lose progress.

## Studio checks

1. Buy from Upgrades on the current export. With the new export, open the paw, check the panel and verify only one purchase occurs per click.
2. Collect six distinct ingredients at tier 1. Confirm three tools and three visuals over the sphere from both clients. Throw one and store one. Check the fourth and fifth items entered the hotbar in order.
3. Trigger a bat stun with both inventories full. Check that other players can pick up the dropped ingredients, and that no held or helper ingredients remain.
4. Check reset, full-load speed, phone input, and live pass purchase and rejoin behavior.
