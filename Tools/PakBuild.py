"""Build an uncompressed, unencrypted UE 5.x (pak version 11) .pak from loose files.

Usage: python -I PakBuild.py <out.pak> <pak/path=local/file> [...]
Paths inside the pak are relative to the mount point ../../../ (for example
CashCleanerSimulator/Config/Tags/NewGangs.ini). Checked byte for byte against
NewCurrencyRUB_P.pak (see README).
"""
import hashlib, struct, sys

def fstring(s):
    if not s:
        return struct.pack('<i', 0)
    b = s.encode('ascii') + b'\0'
    return struct.pack('<i', len(b)) + b

def fnv64_path(path, seed=0):
    h = (0xcbf29ce484222325 + seed) & 0xffffffffffffffff
    for b in path.lower().encode('utf-16-le'):
        h ^= b
        h = (h * 0x100000001b3) & 0xffffffffffffffff
    return h

def build(files):
    files = sorted(files, key=lambda f: f[0].lower())
    body, encoded, entries = b'', b'', []
    for path, data in files:
        offset = len(body)
        header = struct.pack('<qqqI', 0, len(data), len(data), 0) + hashlib.sha1(data).digest() + struct.pack('<BI', 0, 0)
        body += header + data
        entries.append((path, len(encoded)))
        if offset >= 2**32 or len(data) >= 2**32:
            raise SystemExit('files over 4 GB are not supported')
        encoded += struct.pack('<III', 0xE0000000, offset, len(data))
    # path hash index
    ph = struct.pack('<i', len(entries))
    for path, off in entries:
        ph += struct.pack('<Qi', fnv64_path(path), off)
    ph += struct.pack('<i', 0)
    # full directory index: every directory from the root down, files in their own directory
    dirs = {'/': []}
    for path, off in entries:
        parts = path.split('/')
        for i in range(1, len(parts)):
            dirs.setdefault('/'.join(parts[:i]) + '/', [])
        dirs['/'.join(parts[:-1]) + '/' if len(parts) > 1 else '/'].append((parts[-1], off))
    fd = struct.pack('<i', len(dirs))
    for d in sorted(dirs, key=lambda d: (d != '/', d.lower())):
        fd += fstring(d) + struct.pack('<i', len(dirs[d]))
        for name, off in dirs[d]:
            fd += fstring(name) + struct.pack('<i', off)
    index_off = len(body)
    # primary index size is needed for the secondary index offsets
    def primary(ph_off, fd_off):
        return (fstring('../../../') + struct.pack('<iQ', len(entries), 0)
                + struct.pack('<iqq', 1, ph_off, len(ph)) + hashlib.sha1(ph).digest()
                + struct.pack('<iqq', 1, fd_off, len(fd)) + hashlib.sha1(fd).digest()
                + struct.pack('<i', len(encoded)) + encoded + struct.pack('<i', 0))
    size = len(primary(0, 0))
    idx = primary(index_off + size, index_off + size + len(ph))
    footer = (b'\0' * 16 + struct.pack('<BIIqq', 0, 0x5A6F12E1, 11, index_off, len(idx))
              + hashlib.sha1(idx).digest() + b'\0' * 160)
    return body + idx + ph + fd + footer

def main(argv):
    if len(argv) < 3 or argv[1] in ('-h', '--help'):
        print(__doc__)
        return 0
    files = []
    for spec in argv[2:]:
        path, local = spec.split('=', 1)
        files.append((path.replace(chr(92), '/').lstrip('/'), open(local, 'rb').read()))
    open(argv[1], 'wb').write(build(files))
    print('wrote', argv[1], 'with', len(files), 'file(s)')
    return 0

if __name__ == '__main__':
    sys.exit(main(sys.argv))
