"""Import the immutable pre-v3 catalog and its referenced images into Flutter.

Run from any directory: python flutter_app/tool/import_baseline.py [--check]
This copies official artwork without resizing/recompression and records SHA-256
parity. Every source byte comes from the pinned local Git commit, regardless of
the current branch or dirty files. --check validates without modifying files.
UI dictionaries are extracted from GDScript literals, never translated.
"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "flutter_app"
BASELINE_COMMIT = "a2c7a05"


def baseline_bytes(relative):
    """Read an immutable local blob; never fetch or read the Godot checkout."""
    return subprocess.run(
        ["git", "show", f"{BASELINE_COMMIT}:{relative}"], cwd=ROOT,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True,
    ).stdout


def baseline_text(relative):
    return baseline_bytes(relative).decode("utf-8-sig")


def baseline_asset_blobs(relatives):
    """Batch pinned image blobs through one Git process (important on Windows)."""
    requests = [f"{BASELINE_COMMIT}:godot/{relative}" for relative in relatives]
    output = subprocess.run(
        ["git", "cat-file", "--batch"], cwd=ROOT,
        input=("\n".join(requests) + "\n").encode("utf-8"),
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True,
    ).stdout
    position = 0
    for relative in relatives:
        end = output.index(b"\n", position)
        header = output[position:end].split()
        if len(header) != 3 or header[1] != b"blob":
            raise ValueError(f"Missing pinned baseline blob: godot/{relative}")
        size = int(header[2])
        position = end + 1
        data = output[position:position + size]
        if len(data) != size or output[position + size:position + size + 1] != b"\n":
            raise ValueError(f"Incomplete pinned baseline blob: godot/{relative}")
        position += size + 1
        yield relative, data


def write_asset(relative, data, check_only):
    target = APP / relative
    if target.is_file() and target.read_bytes() == data:
        return
    if check_only:
        raise ValueError(f"Imported artifact differs from pinned baseline: {relative}")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(data)


def literal(source, name):
    match = re.search(r"^const " + name + r"\s*:=\s*", source, re.M)
    if not match:
        raise ValueError(f"Missing constant {name}")
    start = match.end()
    opening = source[start]
    closing = {"[": "]", "{": "}"}[opening]
    depth, quoted, escaped = 0, False, False
    end = start
    for end in range(start, len(source)):
        char = source[end]
        if quoted:
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                quoted = False
        elif char == '"':
            quoted = True
        elif char == opening:
            depth += 1
        elif char == closing:
            depth -= 1
            if depth == 0:
                break
    # Remove trailing commas only outside strings.
    raw = source[start:end + 1]
    clean, quoted, escaped = [], False, False
    for index, char in enumerate(raw):
        if quoted:
            clean.append(char)
            if escaped:
                escaped = False
            elif char == "\\":
                escaped = True
            elif char == '"':
                quoted = False
        elif char == '"':
            quoted = True
            clean.append(char)
        elif char != "," or raw[index + 1:].lstrip()[:1] not in ("}", "]"):
            clean.append(char)
    return json.loads("".join(clean))


def sha(data):
    return hashlib.sha256(data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Verify imported artifacts without writing")
    args = parser.parse_args()
    source = baseline_text("godot/scripts/core/app_state.gd")
    ui = {}
    for key, constant in {
        "ui_texts": "UI_TEXTS", "country_labels": "COUNTRY_LABELS",
        "currency_labels": "CURRENCY_LABELS", "about_update_summary": "ABOUT_UPDATE_SUMMARY",
        "about_update_history": "ABOUT_UPDATE_HISTORY",
    }.items():
        ui[key] = literal(source, constant)
    external = json.loads(baseline_text("godot/data/ui_localizations.json"))
    # Preserve Godot's external -> built-in locale -> built-in English precedence.
    ui["external"] = external
    ui["supported_locales"] = literal(source, "SUPPORTED_LOCALES")
    ui["locale_display_names"] = literal(source, "LOCALE_DISPLAY_NAMES")
    ui["locale_display_names"].update({
        "en": "English", "es": "Español", "pt": "Português", "zh": "中文",
        "he": "עברית", "id": "Bahasa Indonesia", "ur": "اردو", "fil": "Filipino",
        "fa": "فارسی", "ms": "Bahasa Melayu", "de": "Deutsch", "ar": "العربية", "fr": "Français",
    })
    ui["country_image_paths"] = literal(source, "COUNTRY_IMAGE_PATHS")
    ui["country_tokens"] = literal(baseline_text("godot/scripts/core/bill_recognition_service.gd"), "COUNTRY_TOKENS")
    write_asset("assets/data/localizations.json", json.dumps(ui, ensure_ascii=False, separators=(",", ":")).encode("utf-8"), args.check)
    catalog_source = baseline_bytes("godot/data/currencyinfo.json")
    write_asset("assets/data/currencyinfo.json", catalog_source, args.check)
    catalog = json.loads(catalog_source.decode("utf-8-sig"))
    paths = set()

    def collect(value):
        if isinstance(value, dict):
            for item in value.values():
                collect(item)
        elif isinstance(value, list):
            for item in value:
                collect(item)
        elif isinstance(value, str) and value.startswith("res://assets/"):
            paths.add(value[6:])
    collect(catalog)
    # Include fallback images only for entries that actually use them.
    for note in catalog["CurrencyInfo"]:
        if not note.get("image_path"):
            collect(ui["country_image_paths"].get(note["country"], ""))
    hashes = {"assets/data/currencyinfo.json": sha(catalog_source)}
    for relative, origin in baseline_asset_blobs(sorted(paths)):
        write_asset(relative, origin, args.check)
        hashes[relative] = sha(origin)
    notes = catalog["CurrencyInfo"]
    manifest = {"baseline_commit": BASELINE_COMMIT, "baseline_version": "2.108",
                "notes": len(notes), "countries": len(set(n["country"] for n in notes)),
                "locales": ui["supported_locales"], "sha256": hashes}
    write_asset("assets/data/baseline_manifest.json", json.dumps(manifest, ensure_ascii=False, indent=2).encode("utf-8"), args.check)
    print(f"{'Verified' if args.check else 'Imported'} {len(notes)} notes, {manifest['countries']} countries, {len(ui['supported_locales'])} locales, {len(paths)} artwork files from local {BASELINE_COMMIT}. Exact byte parity verified.")


if __name__ == "__main__":
    main()
