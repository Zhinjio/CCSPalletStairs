#!/usr/bin/env bash
# Build the Market picture assets into Dist/PalletStairs_Market_P (IoStore container): a texture
# made from Art/PalletStairsIcon.png and a one-product Market data asset that uses it.
#
# Usage: bash Tools/BuildMarket.sh   (from the repository root)
#
# Needs UAssetGUI (E:\Modding\UAssetGUI), retoc (E:\Modding\retoc), ImageMagick, the game's mappings
# in %LOCALAPPDATA%\UAssetGUI\Mappings, Build/Json/DA_Market.json (UAssetGUI tojson of the vanilla
# DA_Market, extracted with retoc), and from the NewGangs repo the vanilla avatar texture JSON
# (D:\Dev\CCSGangResearch\Json\T_SIR9000copper.json) and Tools/RenameAsset.py; Tools/IconTexture.py writes the pixels with alpha.
set -u
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then sed -n '2,11p' "$0"; exit 0; fi
export MSYS_NO_PATHCONV=1
# UAssetGUI's release wants .NET 8; this runs it on the newest installed .NET instead (no popup).
export DOTNET_ROLL_FORWARD=LatestMajor

UASSETGUI='E:\Modding\UAssetGUI\UAssetGUI.exe'
RETOC='E:\Modding\retoc\retoc.exe'
NG='D:\Dev\CCSNewGangs\Tools'
RESEARCH='D:\Dev\CCSGangResearch'
ROOT="$(cd "$(dirname "$0")/.." && pwd -W)"
LEGACY="$ROOT/Build/MarketLegacy"
OUT="$LEGACY/CashCleanerSimulator/Content/Mods/PalletStairs"
PRODUCT_ID='{1FD89078-F12C-4BE3-BF2A-35B43F962608}'

rm -rf "$LEGACY"
mkdir -p "$OUT" "$ROOT/Build/Json" || exit 1

# Texture: a clone of a vanilla 983x983 uncompressed avatar, pixels replaced with our icon.
magick "$ROOT/Art/PalletStairsIcon.png" -resize 983x983 -background none -gravity center -extent 983x983 "$ROOT/Build/Icon983.png" || exit 1
python -I "$NG\\RenameAsset.py" "$RESEARCH\\Json\\T_SIR9000copper.json" "$ROOT/Build/Json/T_market_PalletStairs.json" /Game/Mods/PalletStairs/T_market_PalletStairs || exit 1
"$UASSETGUI" fromjson "$ROOT/Build/Json/T_market_PalletStairs.json" "$OUT/T_market_PalletStairs.uasset" CashCleanerSimulator || exit 1
python -I "$ROOT/Tools/IconTexture.py" "$OUT/T_market_PalletStairs.uexp" "$ROOT/Build/Icon983.png" || exit 1
# 7-step picture (Mark's screenshot, 2026-12-18): same clone, its own pixels
magick "$ROOT/Art/PalletStairsTallIcon.png" -resize 983x983 -background none -gravity center -extent 983x983 "$ROOT/Build/IconTall983.png" || exit 1
python -I "$NG\\RenameAsset.py" "$RESEARCH\\Json\\T_SIR9000copper.json" "$ROOT/Build/Json/T_market_PalletStairsTall.json" /Game/Mods/PalletStairs/T_market_PalletStairsTall || exit 1
"$UASSETGUI" fromjson "$ROOT/Build/Json/T_market_PalletStairsTall.json" "$OUT/T_market_PalletStairsTall.uasset" CashCleanerSimulator || exit 1
python -I "$ROOT/Tools/IconTexture.py" "$OUT/T_market_PalletStairsTall.uexp" "$ROOT/Build/IconTall983.png" || exit 1

# Market data: the crate's product with our id and icon.
python -I "$ROOT/Tools/MakeMarket.py" "$ROOT/Build/Json/DA_Market.json" "$ROOT/Build/Json/DA_PalletStairs_Market.json" \
    --package /Game/Mods/PalletStairs/DA_PalletStairs_Market --icon /Game/Mods/PalletStairs/T_market_PalletStairs \
    --product-id "$PRODUCT_ID" --name "Pallet Stairs" \
    --description "Stairs built from pallets. Freeze them in place to make every step solid." || exit 1
"$UASSETGUI" fromjson "$ROOT/Build/Json/DA_PalletStairs_Market.json" "$OUT/DA_PalletStairs_Market.uasset" CashCleanerSimulator || exit 1

# 7-step stairs (Mark, 2026-12-18), with its own picture.
python -I "$ROOT/Tools/MakeMarket.py" "$ROOT/Build/Json/DA_Market.json" "$ROOT/Build/Json/DA_PalletStairsTall_Market.json" \
    --package /Game/Mods/PalletStairs/DA_PalletStairsTall_Market --icon /Game/Mods/PalletStairs/T_market_PalletStairsTall \
    --product-id '{367700B0-9640-4E30-99CE-9C6F114E8DB4}' --name "7 Step Pallet Stairs" \
    --description "Taller stairs built from pallets: seven steps on a stacked base. Freeze them in place to make every step solid." || exit 1
"$UASSETGUI" fromjson "$ROOT/Build/Json/DA_PalletStairsTall_Market.json" "$OUT/DA_PalletStairsTall_Market.uasset" CashCleanerSimulator || exit 1

"$RETOC" to-zen --version UE5_4 "$LEGACY" "$ROOT/Dist/PalletStairs_Market_P.utoc" || exit 1

# Check: unpack the container again (with the game's global container) and read the product back.
# 0.1.8's first build passed UAssetGUI but its icon names were unresolved ("376"), which crashed the game.
VERIFY="$ROOT/Build/Verify"
rm -rf "$VERIFY" && mkdir -p "$VERIFY/Paks" || exit 1
cp "$ROOT"/Dist/PalletStairs_Market_P.* "$VERIFY/Paks/" || exit 1
cp 'G:\Steam\steamapps\common\Cash Cleaner Simulator\CashCleanerSimulator\Content\Paks\global.utoc' \
   'G:\Steam\steamapps\common\Cash Cleaner Simulator\CashCleanerSimulator\Content\Paks\global.ucas' "$VERIFY/Paks/" || exit 1
"$RETOC" to-legacy --version UE5_4 --no-shaders -f PalletStairs "$VERIFY/Paks" "$VERIFY/Legacy" >/dev/null || exit 1
for pair in DA_PalletStairs_Market:T_market_PalletStairs DA_PalletStairsTall_Market:T_market_PalletStairsTall; do
asset="${pair%%:*}"; tex="${pair##*:}"
"$UASSETGUI" tojson "$VERIFY/Legacy/CashCleanerSimulator/Content/Mods/PalletStairs/${asset:?}.uasset" \
    "$VERIFY/${asset:?}.json" VER_UE5_4 CashCleanerSimulator || exit 1
python -I -c "
import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8'))
v = {x['Name']: x for x in d['Exports'][0]['Data'][0]['Value'][0]['Value']}
icon = v['CustomIcon']['Value']['AssetPath']['PackageName']
print('check:', v['CustomName']['CultureInvariantString'], '| id', v['ProductId']['Value'][0]['Value'], '| icon', icon, '| desc', v['CustomDescription']['CultureInvariantString'])
sys.exit(0 if icon == sys.argv[2] else 'icon path did not survive the container')
" "$VERIFY/${asset:?}.json" "/Game/Mods/PalletStairs/${tex:?}" || exit 1
done
ls -l "$ROOT"/Dist/PalletStairs_Market_P.*
