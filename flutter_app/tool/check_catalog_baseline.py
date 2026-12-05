"""Verify pinned imported notes and artwork remain intact after additions."""

from pathlib import Path
import hashlib
import json
import subprocess

APP = Path(__file__).resolve().parents[1]
ROOT = APP.parent
manifest = json.loads((APP / "assets/data/baseline_manifest.json").read_text())
baseline_commit = manifest["baseline_commit"]
baseline_bytes = subprocess.run(
    ["git", "show", f"{baseline_commit}:godot/data/currencyinfo.json"],
    cwd=ROOT,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    check=True,
).stdout
baseline = json.loads(baseline_bytes.decode("utf-8-sig"))["CurrencyInfo"]
current = json.loads((APP / "assets/data/currencyinfo.json").read_text())["CurrencyInfo"]
current_by_id = {note["note_id"]: note for note in current}

if len(current_by_id) != len(current):
    raise ValueError("Current catalog contains duplicate note IDs.")
if len(baseline) != manifest["notes"]:
    raise ValueError("Pinned catalog count differs from baseline_manifest.json.")

updated_baseline_ids = {"eur_10"}
brl_200_curated_fields = {"series", "issue_year", "review"}
for original in baseline:
    note_id = original["note_id"]
    imported = current_by_id.get(note_id)
    if imported is None:
        raise ValueError(f"Pinned note is missing from the current catalog: {note_id}")
    if note_id in updated_baseline_ids:
        for field in ("country", "currency", "denomination", "note_id"):
            if imported.get(field) != original.get(field):
                raise ValueError(f"Pinned identity changed for {note_id}.{field}")
        if imported.get("series") != "First series (2002)" or imported.get("issue_year") != 2002:
            raise ValueError("eur_10 must retain the reviewed first-series metadata.")
    elif note_id == "brl_200":
        unexpected = set(imported) - set(original) - brl_200_curated_fields
        if unexpected:
            raise ValueError(f"Unexpected brl_200 fields: {sorted(unexpected)}")
        for field, value in original.items():
            if field in brl_200_curated_fields:
                continue
            if field == "recognition":
                imported_recognition = imported.get("recognition", {})
                for recognition_field, original_value in value.items():
                    if recognition_field == "text_tokens":
                        continue
                    if imported_recognition.get(recognition_field) != original_value:
                        raise ValueError(
                            f"Pinned field changed unexpectedly: brl_200.recognition.{recognition_field}"
                        )
                unexpected_recognition = set(imported_recognition) - set(value) - {"text_tokens"}
                if unexpected_recognition:
                    raise ValueError(
                        f"Unexpected brl_200 recognition fields: {sorted(unexpected_recognition)}"
                    )
            elif imported.get(field) != value:
                raise ValueError(f"Pinned field changed unexpectedly: brl_200.{field}")
        if imported.get("series") != "Second Family of the Real" or imported.get("issue_year") != 2020:
            raise ValueError("brl_200 must remain the 2020 Second Family of the Real note.")
        expected_tokens = ["REPÚBLICA FEDERATIVA DO BRASIL", "200 REAIS", "200", "2020"]
        if imported.get("recognition", {}).get("text_tokens") != expected_tokens:
            raise ValueError("brl_200 OCR tokens must match visible front-side text.")
        review = imported.get("review", {})
        steps = review.get("steps", [])
        expected_steps = [
            ("watermark", "backlight", "front", "white_backlight"),
            ("color_shifting_number", "tilt", "front", "none"),
        ]
        expected_english = {
            "watermark": {
                "title_texts": "Check the watermark",
                "instruction_texts": "Hold the note against white light and inspect the watermark area.",
                "expected_texts": "When held to the light, the maned wolf and the value 200 become visible.",
            },
            "color_shifting_number": {
                "title_texts": "Check the color-shifting numeral",
                "instruction_texts": "Tilt the note slowly and inspect the optical security elements.",
                "expected_texts": "Numeral that changes from blue to green when the banknote is moved.",
            },
        }
        if review.get("status") != "ready" or len(steps) != len(expected_steps):
            raise ValueError("brl_200 must keep its two curated release review steps.")
        locales = set(imported["summary_texts"])
        for step, (step_id, method, side, equipment) in zip(steps, expected_steps):
            if (step.get("step_id"), step.get("method"), step.get("side"), step.get("equipment")) != (
                step_id, method, side, equipment
            ):
                raise ValueError(f"brl_200 review step metadata changed unexpectedly: {step_id}")
            for field in ("title_texts", "instruction_texts", "expected_texts"):
                values = step.get(field, {})
                if set(values) != locales or any(not isinstance(value, str) or not value.strip() for value in values.values()):
                    raise ValueError(f"brl_200 {step_id}.{field} must be complete for every active locale.")
                if values.get("en") != expected_english[step_id][field]:
                    raise ValueError(f"brl_200 {step_id}.{field}.en changed unexpectedly.")
    elif imported != original:
        raise ValueError(f"Pinned note changed unexpectedly: {note_id}")

for relative, expected_hash in manifest["sha256"].items():
    if relative == "assets/data/currencyinfo.json":
        continue
    path = APP / relative
    if not path.is_file():
        raise ValueError(f"Pinned artwork is missing: {relative}")
    actual_hash = hashlib.sha256(path.read_bytes()).hexdigest()
    if actual_hash != expected_hash:
        raise ValueError(f"Pinned artwork differs from its imported bytes: {relative}")

print(
    f"Verified {len(baseline)} pinned notes and "
    f"{len(manifest['sha256']) - 1} pinned artwork files."
)
