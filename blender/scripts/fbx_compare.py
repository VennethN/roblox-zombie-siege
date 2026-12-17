"""Compare two binary FBX files by content, ignoring the header (exporter version, creation time) and the
64-bit object ids (Blender derives them per session; the connections between objects keep their order).

Plain Python (no bpy). export_assets.py uses it to keep an existing assets/models/<Name>.fbx untouched when
a fresh export has the same content, so unchanged models keep their file hash and are not uploaded again
(Blender writes the creation time and its own version into every FBX).
"""

import struct
import zlib

SKIP = {b"FBXHeaderExtension", b"CreationTime", b"Creator", b"FileId", b"Documents"}  # Documents: a per-session id
# Strings inside the content that carry the exporter's version
VERSION_PREFIXES = (b"Blender (stable FBX IO)",)


def _read_props(data, pos, count):
    out = []
    for _ in range(count):
        t = data[pos:pos + 1]
        pos += 1
        if t == b"Y":
            out.append(struct.unpack_from("<h", data, pos)[0]); pos += 2
        elif t == b"C":
            out.append(bool(data[pos])); pos += 1
        elif t == b"I":
            out.append(struct.unpack_from("<i", data, pos)[0]); pos += 4
        elif t == b"F":
            out.append(struct.unpack_from("<f", data, pos)[0]); pos += 4
        elif t == b"D":
            out.append(struct.unpack_from("<d", data, pos)[0]); pos += 8
        elif t == b"L":
            out.append(("int64", struct.unpack_from("<q", data, pos)[0])); pos += 8
        elif t in (b"f", b"d", b"l", b"i", b"b"):
            n, enc, clen = struct.unpack_from("<III", data, pos)
            pos += 12
            raw = data[pos:pos + clen]
            pos += clen
            if enc == 1:
                raw = zlib.decompress(raw)
            fmt = {b"f": "f", b"d": "d", b"l": "q", b"i": "i", b"b": "?"}[t]
            out.append(("array", t, struct.unpack("<%d%s" % (n, fmt), raw)))
        elif t in (b"S", b"R"):
            n = struct.unpack_from("<I", data, pos)[0]
            pos += 4
            out.append(bytes(data[pos:pos + n])); pos += n
        else:
            raise ValueError("unknown FBX property type %r" % t)
    return out, pos


def _read_nodes(data, pos, end, wide):
    nodes = []
    head = 25 if wide else 13
    while pos < end:
        if wide:
            node_end, nprops, _plen = struct.unpack_from("<QQQ", data, pos)
        else:
            node_end, nprops, _plen = struct.unpack_from("<III", data, pos)
        name_len = data[pos + head - 1]
        if node_end == 0:
            break
        name = bytes(data[pos + head:pos + head + name_len])
        p = pos + head + name_len
        props_list, q = _read_props(data, p, nprops)
        children = _read_nodes(data, q, node_end - head, wide) if q < node_end - head else []
        nodes.append((name, props_list, children))
        pos = node_end
    return nodes


def parse(path):
    with open(path, "rb") as fh:
        data = fh.read()
    if not data.startswith(b"Kaydara FBX Binary"):
        raise ValueError("not a binary FBX: %s" % path)
    version = struct.unpack_from("<I", data, 23)[0]
    return _read_nodes(data, 27, len(data), version >= 7500)


def _same_value(a, b, tol):
    if isinstance(a, tuple) and a and a[0] == "int64":
        # 64-bit values are the object ids, which Blender derives per session: compare the structure only.
        return isinstance(b, tuple) and bool(b) and b[0] == "int64"
    if isinstance(a, tuple) and a and a[0] == "array":
        if not (isinstance(b, tuple) and b and b[0] == "array") or a[1] != b[1] or len(a[2]) != len(b[2]):
            return False
        if a[1] in (b"f", b"d"):
            return all(abs(x - y) <= tol for x, y in zip(a[2], b[2]))
        return a[2] == b[2]
    if isinstance(a, float) or isinstance(b, float):
        return isinstance(a, (int, float)) and isinstance(b, (int, float)) and abs(a - b) <= tol
    if isinstance(a, bytes) and isinstance(b, bytes) and a.startswith(VERSION_PREFIXES) and b.startswith(VERSION_PREFIXES):
        return True
    return a == b


def _same_nodes(xs, ys, tol, path=""):
    xs = [n for n in xs if n[0] not in SKIP]
    ys = [n for n in ys if n[0] not in SKIP]
    if len(xs) != len(ys):
        return False, "%s: %d vs %d nodes" % (path, len(xs), len(ys))
    for (na, pa, ca), (nb, pb, cb) in zip(xs, ys):
        here = "%s/%s" % (path, na.decode("ascii", "replace"))
        if na != nb or len(pa) != len(pb):
            return False, here
        for i, (a, b) in enumerate(zip(pa, pb)):
            if not _same_value(a, b, tol):
                return False, "%s prop %d" % (here, i)
        ok, where = _same_nodes(ca, cb, tol, here)
        if not ok:
            return False, where
    return True, ""


def same_content(path_a, path_b, tol=1e-5):
    """(True, "") when the two FBX files hold the same scene (header ignored), else (False, where)."""
    try:
        return _same_nodes(parse(path_a), parse(path_b), tol)
    except (ValueError, struct.error, zlib.error) as err:
        return False, "parse error: %s" % err


if __name__ == "__main__":
    import sys
    print(same_content(sys.argv[1], sys.argv[2]))
