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
    elif note_id == "mxn_500":
        curated_fields = {
            "image_path",
            "issue_year",
            "recognition",
            "review",
            "security_features",
            "security_features_texts",
            "series",
            "source",
            "source_url",
            "summary_text",
            "summary_texts",
            "watermark_text",
            "watermark_texts",
        }
        unexpected = set(imported) - set(original) - {"issue_year"}
        if unexpected:
            raise ValueError(f"Unexpected mxn_500 fields: {sorted(unexpected)}")
        for field, value in original.items():
            if field not in curated_fields and imported.get(field) != value:
                raise ValueError(f"Pinned field changed unexpectedly: mxn_500.{field}")
        expected_identity = {
            "country": "Mexico",
            "currency": "mxn",
            "denomination": "500",
            "note_id": "mxn_500",
            "series": "Family G (2018)",
            "issue_year": 2018,
            "image_path": "res://assets/bills_runtime/mx_500_family_g_front.png",
            "source_url": "https://www.banxico.org.mx/billetes-y-monedas/billete-500-pesos-familia-g-c.html",
        }
        for field, value in expected_identity.items():
            if imported.get(field) != value:
                raise ValueError(f"mxn_500 {field} changed unexpectedly.")
        mxn_500_artwork = {
            "assets/bills_runtime/mx_500_family_g_front.png": "78cc4c27b98de029c8cad6794f1a49005d6accedecd5b4adb6eaf249628c510f",
            "assets/bills_runtime/mx_500_family_g_back.png": "d965ad5118e552032f27a048e2075a578c485c2cb8c2ee1256966b1611ff8d0b",
        }
        for relative, expected_hash in mxn_500_artwork.items():
            path = APP / relative
            if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != expected_hash:
                raise ValueError(f"mxn_500 official artwork changed unexpectedly: {relative}")
        features = imported.get("security_features", [])
        feature_texts = imported.get("security_features_texts", {})
        if len(features) != 8 or features != feature_texts.get("en"):
            raise ValueError("mxn_500 must retain its eight reviewed English features.")
        if imported.get("summary_texts", {}).get("en") != imported.get("summary_text"):
            raise ValueError("mxn_500 English summary fields must stay aligned.")
        if imported.get("watermark_texts", {}).get("en") != imported.get("watermark_text"):
            raise ValueError("mxn_500 English watermark fields must stay aligned.")
        if imported.get("recognition", {}).get("text_tokens") != [
            "BANCO DE MÉXICO",
            "QUINIENTOS PESOS",
            "BENITO JUÁREZ",
            "500",
        ]:
            raise ValueError("mxn_500 OCR tokens must match its reviewed front specimen.")
        if "Authorization has not been obtained" not in imported.get("source", ""):
            raise ValueError("mxn_500 source must disclose pending image authorization.")
        locales = set(
            json.loads((APP / "assets/data/localizations.json").read_text())["supported_locales"]
        )
        for field in ("summary_texts", "watermark_texts", "security_features_texts"):
            values = imported.get(field, {})
            if set(values) != locales:
                raise ValueError(f"mxn_500 {field} must cover every active locale.")
            if field == "security_features_texts":
                if any(
                    len(values[locale]) != 8
                    or any(not isinstance(text, str) or not text.strip() for text in values[locale])
                    for locale in locales
                ):
                    raise ValueError("mxn_500 localized security features must contain eight texts.")
            elif any(not isinstance(values[locale], str) or not values[locale].strip() for locale in locales):
                raise ValueError(f"mxn_500 {field} contains an empty locale.")
        recognition = imported.get("recognition", {})
        if (
            recognition.get("front_reference") != imported["image_path"]
            or recognition.get("denomination_tokens") != ["500"]
            or not recognition.get("text_tokens")
        ):
            raise ValueError("mxn_500 recognition metadata is incomplete.")
        review = imported.get("review", {})
        steps = review.get("steps", [])
        expected_steps = [
            ("raised_print", "touch", "front", "none", None),
            ("cotton_paper", "touch", "both", "none", None),
            ("watermark", "backlight", "front", "white_backlight", None),
            ("matching_folios", "visual", "front", "none", None),
            ("dynamic_thread_motion", "tilt", "front", "none", None),
            ("dynamic_thread_backlight", "backlight", "front", "white_backlight", None),
            ("multicolor_denomination", "tilt", "front", "none", None),
            ("linear_backgrounds", "visual", "both", "none", None),
            ("uv_fluorescence", "uv", "both", "external_uv_lamp", True),
        ]
        if review.get("status") != "ready" or len(steps) != len(expected_steps):
            raise ValueError("mxn_500 must retain its nine reviewed release steps.")
        if len({step.get("step_id") for step in steps}) != len(expected_steps):
            raise ValueError("mxn_500 review step IDs must remain unique.")
        for step, expected in zip(steps, expected_steps):
            metadata = tuple(step.get(key) for key in ("step_id", "method", "side", "equipment", "optional"))
            if metadata != expected:
                raise ValueError(f"mxn_500 review metadata changed unexpectedly: {expected[0]}.")
            for field in ("title_texts", "instruction_texts", "expected_texts"):
                values = step.get(field, {})
                if set(values) != locales or any(
                    not isinstance(value, str) or not value.strip()
                    for value in values.values()
                ):
                    raise ValueError(f"mxn_500 {step['step_id']}.{field} is incomplete.")
        # Pin every reviewed locale, feature, OCR token, and release review
        # string without duplicating the full catalog entry in this script.
        curated_projection = {
            "identity": {field: imported.get(field) for field in expected_identity},
            "source": imported.get("source"),
            "summary": {
                "legacy": imported.get("summary_text"),
                "localized": imported["summary_texts"],
            },
            "watermark": {
                "legacy": imported.get("watermark_text"),
                "localized": imported["watermark_texts"],
            },
            "security_features": {
                "legacy": features,
                "localized": feature_texts,
            },
            "recognition": imported["recognition"],
            "review": {"status": review["status"], "steps": []},
        }
        for step in steps:
            step_projection = {
                field: step.get(field)
                for field in ("step_id", "method", "side", "equipment", "optional")
            }
            step_projection["texts"] = {
                field: step[field]
                for field in ("title_texts", "instruction_texts", "expected_texts")
            }
            curated_projection["review"]["steps"].append(step_projection)
        curated_hash = hashlib.sha256(
            json.dumps(curated_projection, ensure_ascii=False, separators=(",", ":")).encode()
        ).hexdigest()
        if curated_hash != "eeed30e87f50054ba90cf31956be04dc1af705d8837569f1f6b679e48b602583":
            raise ValueError("mxn_500 reviewed catalog content fingerprint changed.")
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
