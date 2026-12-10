"""Build the v218 offline Lua release from a matching local APK."""
from argparse import ArgumentParser
from hashlib import file_digest, sha256
import json
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

ROOT = Path(__file__).resolve().parents[1]
LUA_PREFIX = "assets/luaScript/"
CLIENT_PATCHES = ("client-v217.json", "client-v218.json")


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
        raise ValueError("Client Lua patch did not produce the expected content")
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
        raise ValueError("AndroidManifest.xml patch did not produce the expected content")
    return bytes(result)


def build(base, output):
    rules = [json.loads((ROOT / "patches" / file).read_text(encoding="utf-8"))
             for file in CLIENT_PATCHES]
    with base.open("rb") as archive:
        digest = file_digest(archive, "sha256").hexdigest()
    start = next((i for i, step in enumerate(rules) if digest in step["bases"].values()), None)
    if start is None:
        raise ValueError("Use the project's verified local v216, v217 or v218 APK")

    source = ROOT / "src"
    replacements = {file.relative_to(source).as_posix(): file.read_bytes()
                    for file in (source / LUA_PREFIX).rglob("*.lua")}
    with ZipFile(base) as apk:
        client_files = {}
        manifest = apk.read("AndroidManifest.xml")
        for step in rules[start:]:
            for name, mapping in step["client"].items():
                data = client_files[name] if name in client_files else apk.read(name)
                client_files[name] = revise_lua(data, mapping)
            manifest = revise_manifest(manifest, step["manifest"])
        replacements.update(client_files)
        replacements["AndroidManifest.xml"] = manifest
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
    parser.add_argument("--base", type=Path, required=True, help="Verified local v216, v217 or v218 APK")
    parser.add_argument("--out", type=Path, required=True, help="Path for a new unsigned APK")
    args = parser.parse_args()
    try:
        build(args.base, args.out)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
    print(f"Built unsigned APK at {args.out}")


if __name__ == "__main__":
    main()
