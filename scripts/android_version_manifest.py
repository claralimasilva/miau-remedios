"""Build the Android update manifest only from a real signed APK."""
import argparse
import hashlib
import json
import re
from pathlib import Path

APP = "miau-remedios"
ROOT = "https://github.com/claralimasilva/miau-remedios/releases/download/"
TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+")


def create(tag, apk, notes):
    if not TAG.fullmatch(tag):
        raise ValueError("Invalid stable tag")
    name = f"{APP}-{tag[1:]}.apk"
    if apk.name != name or not apk.is_file() or not apk.stat().st_size:
        raise ValueError("Missing or unexpected APK")
    with apk.open("rb") as source:
        checksum = hashlib.file_digest(source, "sha256").hexdigest()
    url = ROOT + tag + "/" + name
    return {"schema": 1, "app": APP, "tag": tag, "apkUrl": url,
            "checksumUrl": url + ".sha256", "sha256": checksum,
            "notes": notes.strip()[:16000]}


def published(release_pages):
    candidates = []
    for page in release_pages:
        for release in page:
            tag = release.get("tag_name", "")
            if (release.get("draft") or release.get("prerelease")
                    or not release.get("published_at") or not TAG.fullmatch(tag)):
                continue
            name = f"{APP}-{tag[1:]}.apk"
            assets = {a["name"]: a for a in release.get("assets", [])}
            def present(asset_name):
                asset = assets.get(asset_name, {})
                return (asset.get("state") == "uploaded" and asset.get("size", 0) > 0
                        and asset.get("browser_download_url") == ROOT + tag + "/" + asset_name)
            if all(present(a) for a in (name, name + ".sha256", "version.json")):
                candidates.append(tag)
    if not candidates:
        raise ValueError("No complete stable Android release with manifest")
    return max(candidates, key=lambda tag: tuple(map(int, tag[1:].split("."))))


def validate(tag, data, checksum_text):
    name = f"{APP}-{tag[1:]}.apk"
    url = ROOT + tag + "/" + name
    checksum = checksum_text.split()[0]
    if (not TAG.fullmatch(tag) or data.get("schema") != 1
            or data.get("app") != APP or data.get("tag") != tag
            or data.get("apkUrl") != url or data.get("checksumUrl") != url + ".sha256"
            or not re.fullmatch(r"[a-f0-9]{64}", checksum)
            or data.get("sha256") != checksum
            or not isinstance(data.get("notes"), str) or len(data["notes"]) > 16000):
        raise ValueError("Invalid published manifest")


def manual_notes(tag, changelog):
    from generate_changelog import split_unreleased, GENERIC_NOTE
    pattern = rf"^## \[{re.escape(tag[1:])}\][^\n]*\n(.*?)(?=^## \[|\Z)"
    match = re.search(pattern, changelog, re.M | re.S)
    return (match.group(1).strip() if match else split_unreleased(changelog)[0]) or "- " + GENERIC_NOTE


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["create", "select", "validate", "manual-notes"])
    parser.add_argument("--tag")
    parser.add_argument("--apk", type=Path)
    parser.add_argument("--notes", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--releases", type=Path)
    parser.add_argument("--checksum", type=Path)
    args = parser.parse_args()
    if args.mode == "select":
        print(published(json.loads(args.releases.read_text())))
    elif args.mode == "validate":
        validate(args.tag, json.loads(args.output.read_text()), args.checksum.read_text())
    elif args.mode == "manual-notes":
        args.output.write_text(manual_notes(args.tag, args.notes.read_text()), encoding="utf-8")
    else:
        data = create(args.tag, args.apk, args.notes.read_text(encoding="utf-8"))
        args.output.write_text(json.dumps(data, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
