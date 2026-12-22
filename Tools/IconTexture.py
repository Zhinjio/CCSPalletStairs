"""Write the Market icon PNG, with its transparency, into the cloned avatar texture.

Usage:
  python -I Tools/IconTexture.py <texture.uexp> <icon.png>

Same layout checks as CCSNewGangs/Tools/AvatarTexture.py (983x983 B8G8R8A8, ten inline mips), but
keeps the PNG's alpha: AvatarTexture switches alpha off and on again, which made every pixel opaque
and gave the 0.1.12 icon a black background. Fully transparent pixels get the Market tile's purple
(sampled from Mark's screenshot) as color, so filtering does not pull dark fringes into the edges.
"""
import struct
import subprocess
import sys

TILE = "srgb(109,57,127)"


def main():
    if len(sys.argv) != 3 or sys.argv[1] in ("-h", "--help"):
        sys.exit(__doc__)
    uexp, png = sys.argv[1], sys.argv[2]
    data = bytearray(open(uexp, "rb").read())
    pf = data.find(b"PF_B8G8R8A8\0")
    w, h = struct.unpack_from("<2i", data, pf - 16)
    mips = struct.unpack_from("<i", data, pf + 16)[0]
    if (w, h) != (983, 983) or mips != 10:
        sys.exit("unexpected texture header: %dx%d, %d mips" % (w, h, mips))

    o = pf + 24
    for m in range(mips):
        size = w * h * 4
        tw, th, td, nxt = struct.unpack_from("<4i", data, o + size)
        if (tw, th, td) != (w, h, 1) or nxt != (m + 1) % mips:
            sys.exit("mip %d trailer mismatch: %r" % (m, (tw, th, td, nxt)))
        # color: the icon flattened on the tile color; alpha: the icon's own alpha
        px = subprocess.run(["magick", png, "-resize", "%dx%d!" % (w, h),
                             "(", "+clone", "-background", TILE, "-alpha", "remove", ")",
                             "+swap", "-compose", "CopyOpacity", "-composite",
                             "-depth", "8", "BGRA:-"],
                            check=True, capture_output=True).stdout
        if len(px) != size:
            sys.exit("mip %d: magick gave %d bytes, want %d" % (m, len(px), size))
        data[o:o + size] = px
        o += size + 16
        w, h = max(1, w // 2), max(1, h // 2)

    open(uexp, "wb").write(data)
    print("wrote %d mips with alpha into %s" % (mips, uexp))


if __name__ == "__main__":
    main()
