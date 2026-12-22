"""Make the Pallet Stairs Market data asset from the game's DA_Market (UAssetGUI JSON).

Usage:
  python -I Tools/MakeMarket.py <DA_Market.json> <out.json> --package /Game/Mods/PalletStairs/DA_PalletStairs_Market
      --icon /Game/Mods/PalletStairs/T_market_PalletStairs --product-id {GUID}

Keeps only the crate's product (the stairs are delivered as a crate), gives it our product id and
our icon, name and description, and drops every other export. The mod's script copies this
product into the Market and sets the price and tag itself. The icon has to come
from a cooked asset: setting CustomIcon from Lua crashed UE4SS 3.0.1 (PalletStairs 0.1.6).
"""
import argparse
import hashlib
import json
import sys


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("src")
    ap.add_argument("dst")
    ap.add_argument("--package", required=True)
    ap.add_argument("--icon", required=True, help="texture package path, /Game/... without extension")
    ap.add_argument("--product-id", required=True)
    ap.add_argument("--name", required=True, help="Market name")
    ap.add_argument("--description", required=True, help="Market description")
    a = ap.parse_args()

    with open(a.src, encoding="utf-8") as f:
        d = json.load(f)
    if d["FolderName"] != "/Game/Core/Market/DA_Market":
        sys.exit("not DA_Market: " + d["FolderName"])
    main_ex = [e for e in d["Exports"] if e["ObjectName"] == "DA_Market"]
    if len(main_ex) != 1:
        sys.exit("DA_Market export not found")
    ex = main_ex[0]
    prods = ex["Data"][0]["Value"]
    crate = [p for p in prods if '"/Game/Core/Objects/BP_Crate"' in json.dumps(p)]
    if len(crate) != 1:
        sys.exit("expected one crate product, found %d" % len(crate))
    crate = crate[0]
    v = {p["Name"]: p for p in crate["Value"]}
    if v["PackSpawnRequests"]["Value"]:
        sys.exit("crate product references pack exports; cannot drop them")
    v["ProductId"]["Value"][0]["Value"] = a.product_id.upper()
    v["bCustomIconSet"]["Value"] = True
    icon_name = a.icon.rsplit("/", 1)[1]
    v["CustomIcon"]["Value"]["AssetPath"]["PackageName"] = a.icon
    v["CustomIcon"]["Value"]["AssetPath"]["AssetName"] = icon_name
    # Name and description are cooked in too: setting CustomDescription from Lua made the product
    # vanish from the Market (0.1.6 to 0.1.11; bm_more_containers notes the same).
    for field, flag, text in (("CustomName", "bCustomNameSet", a.name),
                              ("CustomDescription", "bCustomDescriptionSet", a.description)):
        prop = v[field]
        prop["HistoryType"] = "Base"
        prop["Namespace"] = ""
        prop["CultureInvariantString"] = text
        prop["Value"] = hashlib.md5((a.package + "." + field).encode()).hexdigest().upper()   # unique per asset
        v[flag]["Value"] = True
    ex["Data"][0]["Value"] = [crate]

    new_name = a.package.rsplit("/", 1)[1]
    ex["ObjectName"] = new_name
    ex["CreateBeforeSerializationDependencies"] = []
    ex["SerializationBeforeSerializationDependencies"] = []
    d["Exports"] = [ex]
    d["FolderName"] = a.package
    # New names go inside the block of names referenced from export data: retoc's zen package keeps
    # only those, and a name past the block crashed the game ("Bad name index 376/366", 0.1.8).
    nm = d["NameMap"]
    at = d["NamesReferencedFromExportDataCount"]
    for n in (a.package, new_name, a.icon, icon_name):
        if n not in nm:
            nm.insert(at, n)
            at += 1
        elif nm.index(n) >= at:
            sys.exit("name %r is outside the export-data names" % n)
    d["NamesReferencedFromExportDataCount"] = at
    with open(a.dst, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2, ensure_ascii=False)
    print("%s: crate product, id %s, icon %s" % (a.package, a.product_id, a.icon))


if __name__ == "__main__":
    main()
