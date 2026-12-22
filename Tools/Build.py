"""Build PalletStairs for Vortex.

Usage: python -I Tools/Build.py   (run from the repository root)
Writes Dist/PalletStairs_P.pak (the tag) and Dist/PalletStairs-test.zip with game-rooted paths, the way the CCS Vortex extension copies
them; its name stays fixed so Vortex treats each build as the same mod. The version (VERSION in
main.lua) goes in VERSION.txt.
"""
import os, re, subprocess, sys, zipfile

MODS = 'CashCleanerSimulator/Binaries/Win64/ue4ss/Mods/'
SRC = 'Mod/PalletStairs'
ZIP = 'Dist/PalletStairs-test.zip'
TAGS = 'CashCleanerSimulator/Config/Tags/PalletStairs.ini'

def main():
    if len(sys.argv) > 1:
        print(__doc__)
        return 0
    with open(SRC + '/Scripts/main.lua', encoding='utf-8') as f:
        m = re.search(r'^local VERSION = "([^"]+)"', f.read(), re.M)
    if not m:
        print('VERSION not found in main.lua')
        return 1
    os.makedirs('Dist', exist_ok=True)
    rc = subprocess.call([sys.executable, '-I', 'Tools/PakBuild.py', 'Dist/PalletStairs_P.pak',
                          TAGS + '=Mod/PakSource/' + TAGS])
    if rc:
        return rc
    with zipfile.ZipFile(ZIP, 'w', zipfile.ZIP_DEFLATED) as z:
        for base, _, files in os.walk(SRC):
            for name in sorted(files):
                local = os.path.join(base, name)
                rel = os.path.relpath(local, SRC).replace(os.sep, '/')
                z.write(local, MODS + 'PalletStairs/' + rel)
        z.writestr(MODS + 'PalletStairs/VERSION.txt', 'PalletStairs %s\n' % m.group(1))
        z.write('Dist/PalletStairs_P.pak', 'CashCleanerSimulator/Content/Paks/~mods/PalletStairs_P.pak')
        # the Market picture assets, built by Tools/BuildMarket.sh
        for ext in ('pak', 'ucas', 'utoc'):
            z.write('Dist/PalletStairs_Market_P.' + ext, 'CashCleanerSimulator/Content/Paks/~mods/PalletStairs_Market_P.' + ext)
    print('PalletStairs %s: %s %d bytes' % (m.group(1), ZIP, os.path.getsize(ZIP)))
    return 0

if __name__ == '__main__':
    sys.exit(main())
