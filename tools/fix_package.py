"""Repairs an exported app: gives every content provider its own address, and writes a plain zip.

Godot 4.8 gives all providers in the manifest the address "<app id>.fileprovider", also the one
that androidx only uses at the start. Two owners of one address are not allowed; the phone then
decides who gets the update file of the game, and may call it an "invalid package".

The result has no signature and is not aligned: run zipalign and apksigner afterwards.

Usage: python tools/fix_package.py <in.apk> <out.apk>
       python tools/fix_package.py --check <app.apk>
Exit codes: 0 success | 1 two providers share an address, or the manifest is not as expected
"""
import re
import struct
import sys
import zipfile

MANIFEST = "AndroidManifest.xml"
STARTUP = "androidx.startup.InitializationProvider"
# As long as ".fileprovider", so that nothing else in the file has to move.
OLD, NEW = ".fileprovider", ".startupfiles"
SIGNATURE = re.compile(r"META-INF/(MANIFEST\.MF|[^/]+\.(SF|RSA|DSA|EC))$")
STRING_POOL, START_TAG = 0x0001, 0x0102


def read_strings(data: bytes, at: int) -> list[tuple[int, str]]:
    """Place and text of every string in the pool that starts at `at`. Godot writes UTF-16."""
    count, _styles, flags, start = struct.unpack_from("<4I", data, at + 8)
    if flags & 0x100:
        sys.exit("The manifest has UTF-8 strings; this tool only knows UTF-16")
    found = []
    for i in range(count):
        place = at + start + struct.unpack_from("<I", data, at + 28 + 4 * i)[0]
        size = struct.unpack_from("<H", data, place)[0]
        found.append((place + 2, data[place + 2:place + 2 + size * 2].decode("utf-16-le")))
    return found


def providers(data: bytes) -> list[tuple[str, str, int]]:
    """Class, address and number of the address in the string pool, for every provider."""
    strings: list[tuple[int, str]] = []
    found = []
    at = struct.unpack_from("<H", data, 2)[0]
    while at < len(data):
        kind, header, size = struct.unpack_from("<HHI", data, at)
        if kind == STRING_POOL:
            strings = read_strings(data, at)
        elif kind == START_TAG:
            tag, first, step, count = struct.unpack_from("<4xI3H", data, at + header)
            if strings[tag][1] == "provider":
                values = {}
                for i in range(count):
                    _space, name, raw = struct.unpack_from("<3I", data, at + header + first + i * step)
                    values[strings[name][1]] = raw
                found.append((strings[values["name"]][1], strings[values["authorities"]][1], values["authorities"]))
        at += size
    return found


def repair(data: bytes) -> bytes:
    fixed = bytearray(data)
    strings = read_strings(data, struct.unpack_from("<H", data, 2)[0])
    for name, address, number in providers(data):
        if name == STARTUP and address.endswith(OLD):
            if [n for _, _, n in providers(data)].count(number) > 1:
                sys.exit("Both providers use the same string; it cannot be changed for one of them")
            place = strings[number][0]
            fixed[place:place + len(address) * 2] = (address.removesuffix(OLD) + NEW).encode("utf-16-le")
    return bytes(fixed)


def check(data: bytes) -> None:
    found = providers(data)
    addresses = [address for _, address, _ in found]
    if not found or len(set(addresses)) != len(addresses):
        sys.exit(f"Providers share an address: {found}")
    if not any(name.endswith("FileProvider") and address.endswith(OLD) for name, address, _ in found):
        sys.exit("The FileProvider lost its address; updates and shared pictures need it")
    print("Providers: " + ", ".join(addresses))


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    if sys.argv[1] == "--check":
        with zipfile.ZipFile(sys.argv[2]) as app:
            check(app.read(MANIFEST))
        return
    with zipfile.ZipFile(sys.argv[1]) as old, zipfile.ZipFile(sys.argv[2], "w") as new:
        for entry in old.infolist():
            if SIGNATURE.match(entry.filename):
                continue
            data = old.read(entry)
            if entry.filename == MANIFEST:
                data = repair(data)
                check(data)
            plain = zipfile.ZipInfo(entry.filename, (1981, 1, 1, 1, 1, 2))
            plain.compress_type = entry.compress_type
            plain.external_attr = 0o644 << 16
            new.writestr(plain, data)


if __name__ == "__main__":
    main()
