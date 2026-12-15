"""Execute the prepared FramewispActions source at a fake Roblox boundary."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile
from framewisp_export import load_prepared_export

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--luau", default="luau")
args = parser.parse_args()
tree = load_prepared_export().getroot()
actions = next(i for i in tree.iter("Item") if i.attrib["class"] == "LocalScript"
               and i.findtext("./Properties/string[@name='Name']") == "FramewispActions")
source = actions.findtext("./Properties/ProtectedString[@name='Source']")
external = 'BEGIN BLENDER MAIN MENUS' not in source
paths = {
    "PetsController": "src/client/Controllers/PetsController.luau",
    "Pets": "src/shared/Constants/Pets.luau",
    "MoneyFormat": "src/shared/MoneyFormat.luau",
    "HelperButton": "src/client/UI/HelperButton.luau",
    "NotificationBadge": "src/client/UI/NotificationBadge.luau",
    "MenuNotifications": "src/client/UI/MenuNotifications.luau",
    "UpgradeBadgeState": "src/client/UI/UpgradeBadgeState.luau",

    "UIRegistry": "src/client/UI/UIRegistry.luau",
    "FramewispMenus": "src/client/UI/FramewispMenus.luau",
    "PanelManager": "src/client/UI/PanelManager.luau",
}
bundle = "local sources = {\n" + "\n".join(
    f"[{json.dumps(name)}] = {json.dumps((root / path).read_text(encoding='utf-8'), ensure_ascii=False)},"
    for name, path in paths.items()
) + "\n}\n"
parents = {child: parent for parent in tree.iter("Item") for child in parent.findall("Item")}
for i, parent in parents.items():
    name = i.findtext("./Properties/string[@name='Name']", "").removesuffix("_panel")
    if i.attrib["class"] == "Frame" and name in ("Settings", "Upgrades", "Shop", "Index", "Cosmetics"):
        if parent.findtext("./Properties/string[@name='Name']") in (
                "Be a Blender! Desktop", "Be a Blender! DesktopContent"):
            assert i.findtext("./Properties/bool[@name='Visible']") == "false", name
fixture = (root / "tests/framewisp_menus.spec.luau").read_text(encoding="utf-8")
with tempfile.TemporaryDirectory(prefix="blender-menu-tests-") as directory:
    test = Path(directory) / "menus.luau"
    test.write_text("local externalMenus = " + str(external).lower() + "\nlocal actionSource = " + json.dumps(source) + "\n" + bundle + fixture, encoding="utf-8")
    subprocess.run([args.luau, str(test)], cwd=root, check=True)
