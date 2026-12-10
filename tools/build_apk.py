"""Build the v217 offline Lua release from a matching local APK."""
from argparse import ArgumentParser
from hashlib import file_digest, sha256
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
LUA_PREFIX = "assets/luaScript/"


def checksum(data):
    return sha256(data).hexdigest()


def revise_lua(data, patch):
    if checksum(data) == patch["after"]:
        return data
    if checksum(data) != patch["before"]:
        raise ValueError("Unexpected client Lua content")
    rows = data.decode("utf-8").splitlines(keepends=True)
    for change in reversed(patch["edits"]):
        line = change["line"]
        rows[line:line + change["remove"]] = [change["insert"]]
    result = "".join(rows).encode("utf-8")
    if checksum(result) != patch["after"]:
        raise ValueError("Client Lua patch did not match the v217 release")
    return result


def revise_manifest(data, patch):
    if checksum(data) == patch["after"]:
        return data
    if checksum(data) != patch["before"]:
        raise ValueError("Unexpected AndroidManifest.xml content")
    result = bytearray(data)
    for index, old, new in patch["bytes"]:
        if result[index] != old:
            raise ValueError("Unexpected AndroidManifest.xml byte")
        result[index] = new
    if checksum(result) != patch["after"]:
        raise ValueError("AndroidManifest.xml patch did not match the v217 release")
    return bytes(result)


def build(base, output):
    rules = json.loads((ROOT / "patches" / "client-v217.json").read_text(encoding="utf-8"))
    with base.open("rb") as archive:
        if file_digest(archive, "sha256").hexdigest() not in rules["bases"].values():
            raise ValueError("Use the project’s verified local v216 or v217 APK")
    source = ROOT / "src"
    replacements = {file.relative_to(source).as_posix(): file.read_bytes()
                    for file in (source / LUA_PREFIX).rglob("*.lua")}
    with ZipFile(base) as apk:
        for name, mapping in rules["client"].items():
            replacements[name] = revise_lua(apk.read(name), mapping)
        replacements["AndroidManifest.xml"] = revise_manifest(apk.read("AndroidManifest.xml"), rules["manifest"])
        with ZipFile(output, mode="x", compression=ZIP_DEFLATED) as release:
            for info in apk.infolist():
                name = info.filename
                if name.startswith("META-INF/"):
                    continue
                data = replacements.pop(name) if name in replacements else apk.read(info)
                release.writestr(info, data)
            for name, data in sorted(replacements.items()):
                release.writestr(name, data)


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--base", type=Path, required=True, help="Verified local v216 or v217 APK")
    parser.add_argument("--out", type=Path, required=True, help="Path for a new unsigned APK")
    args = parser.parse_args()
    try:
        build(args.base, args.out)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    print(f"Built unsigned APK at {args.out}")


if __name__ == "__main__":
    main()
